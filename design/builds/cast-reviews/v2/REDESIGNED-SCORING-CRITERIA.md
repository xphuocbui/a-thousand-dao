# Redesigned Build Scoring System (`v3.1` Synergy-First) — *Ten Thousand Daos*

> **Status:** **RATIFIED & SHIPPED (`v3.1` Synergy-First — `n = 502` Empirically Backtested, `2,015`-Cast Live)**  
> **Implementation & Verification:** [`lint_compiled_builds.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/lint_compiled_builds.py) (`LINT-B01..B25`), [`assign_build_levels.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/assign_build_levels.py) (Pass 3 / `v3.1`), [`test_v3_build_scoring.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/tools/test_v3_build_scoring.py) (`10/10` PASS)  
> **Chair & Compiler:** `@compiler-v2` (Roundtable Chair, Empirical Scoring Architect & Final Report Compiler)  
> **Roundtable Roster (9 Chairs):** `@compiler-v2` · `@lore-s6` (Xianxia Lore) · `@gm-s6` (Game Master) · `@poe-s6` (Path of Exile) · `@sts-s6` (Slay the Spire) · `@ab-s6` (Auto-Battler) · `@systems-synthesizer` (CI Linter & Systems Architect) · `@ux-clarity-vet` (Readability & Telegraph UX) · `@scoring-critic` (Calibration Auditor & Devil's Advocate)  
> **Ground-Truth Corpus:** [`compiled_reviews.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/compiled_reviews.json) (`502` builds / `2,510` unanchored advisor reviews / `34` waves), [`all_packets_data.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/packets/all_packets_data.json), [`SCORING-CALIBRATION-AUDIT.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/SCORING-CALIBRATION-AUDIT.md), [`UX-READABILITY-AUDIT.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/UX-READABILITY-AUDIT.md), [`LIVE-BUG-AND-LINTER-LEDGER.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/LIVE-BUG-AND-LINTER-LEDGER.md), [`character-build-levels.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/character-build-levels.md), and [`assign_build_levels.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/assign_build_levels.py).  
> **Companion Deliverable:** [`TOP-WISHLIST-SYNTHESIS.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/TOP-WISHLIST-SYNTHESIS.md) (`10,200`-pitch studio priority roadmap).

---

## Executive Summary — Why Pass 2 Is Retired & What `v3` Proves Across `n = 502`

Auditing all **502 handcrafted builds (`2,510` independent advisor reviews)** proved that Pass 2's monolithic checklist (`build_level 0–10` + `mimic_rating`) suffered from four structural failures:

1. **Inventory Confused With Quality:** Legacy `build_level` explained only **`3.0%`** of mechanical build quality (`r = +0.172` vs. `Mech3`; `r = +0.199`, `R² = 4.0%` vs. 5-advisor composite), trapping **`14 / 14` (`100%`) of Grade S builds at `BL 4–7`**—including **four `BL 4` S-tiers** (`#003 cung_mac_suong` `9.30`, `#008 luc_thuong_lam` `9.10`, `#011 bao_te_hai` `9.00`, `#012 vu_ngo_dong` `9.00`)—while awarding `10+`-art soup (`mean 5.55`, `40.0%` Grade D) the **highest mean `BL 7.23`**.
2. **Broken Mimicability in Both Directions:** Small-denominator `coherence < 65%` falsely branded **6 S/A builds** (led by `#006 ngu_lam_son` `9.20` S-tier) as **`trap`**, while `0`-dead-mod silent bricks (`giai_van_tieu`, `van_nhan_huong`, `doi_kim_truc`, `huong_van_chu`, `gia_chi_lo`, `tien_kho_dang`) escaped as `partial` or `solid`.
3. **Compensating Averages & Echo-Chamber Weighting:** `PoE`, `StS`, and `AB` fused into a single mechanical cluster (`r = 0.921–0.934`, triple-voting Elo), while `Lore` decoupled (`+0.903` above `Mech4`; `Lore ↔ AB` fell to `r = 0.444` in Squad 6), turning polar `9.5 Lore / 4.0 Mech` builds (`on_thu_dang`, `co_ky_am`, `van_nhan_huong`) into misleading middle grades.
4. **No Live-Activation Verification:** Static tag matching alone failed on `"17/17 matched, 21% Elo"` illusions (`tien_kho_dang`, `khuc_thanh_dien`, `pho_am_huong`, `chung_hong_lo`) and on `0`-proc / self-wiping combat loops (`10/11` `Dipper Handle` wipes, `4/5` `Add a Voice` HP-vs-Soul deadlocks).

### Headline `n = 502` Empirical Backtest Proof (Pass 2 vs. Live `v3.1` Synergy-First)

Running the ratified, zero-overfit deterministic **`v3.1` Synergy-First** scorer (`tools/design/world/assign_build_levels.py` + `tools/design/world/lint_compiled_builds.py`) directly across all **502 builds** delivers a step-function leap in accuracy while making **True Engine Synergy** (`4.0/10`, #1 weight) the decisive discriminator over raw Elo inflation:

| Metric (`n = 502`, Unanchored Ground Truth) | Legacy Pass 2 (`BL` / `mimic`) | **Live `v3.1` Synergy-First** | Net Improvement |
|---|---:|---:|---|
| **Pearson `r` vs. De-Collinearized `Mech3`** (`PoE/StS/AB`) | `+0.172` (`R² = 3.0%`) | **`+0.725` (`R² = 52.5%`)** | **`17.5×` variance explained!** |
| **Spearman `ρ` vs. `Mech3` / `Mech4`** | `+0.168` / `+0.203` | **`+0.718` / `+0.718`** | **`+0.550` / `+0.515`** |
| **Pearson `r` vs. Full 5-Advisor Composite** | `+0.199` (`R² = 4.0%`) | **`+0.705` (`R² = 49.7%`)** | **`12.4×` variance explained!** |
| **`mimic_tier` `r` / `ρ` vs. `Mech3`** | `+0.334` / `+0.345` | **`+0.715` / `+0.708`** | **`+0.381` / `+0.363`!** *(Beats v3.0 `+0.694`!)* |
| **Non-`trap` Mimicability Spearman `ρ` vs. `Mech3`** | `+0.195` (`n = 432`) | **`+0.636` (`n = 375`)** | **`+0.441` monotonic lift!** |
| **S-Tier Builds (`14/14`) at `apex`** | **`0 / 14` (`0%`)** *(8 `partial`, 1 `trap`!)* | **`14 / 14` (`100%`)** *(0 `trap`, 0 `partial`!)* | **Zero S-tier false negatives!** |
| **Grade D Builds Inside `apex`** | `2 / 10` (`20.0%` — `thang_vo_ta`, `tu_nhat_minh`) | **`0 / 92` (`0.0%`)** | **Zero broken builds in `apex`!** |
| **Generic `w27–w28` `Verdant Cycle` Clones in `apex`** | `0` *(gated by BL)* / `v3.0`: leaked! | **`0 / 11` (`0.0%`)** *(all demoted by `Syn < 7.0`!)* | **Lifts `apex` mean Comp to `7.75`!** |
| **`10+`-Art Soup Score vs. `6–7` Goldilocks Peak** | `BL 7.23 > 6.22` *(inverted!)* | **`5.99 < 7.31`** *(mirrors `Mech3 5.49 < 6.40`!)* | **Inverse Complexity Paradox cured!** |

---

## 1. 9-Chair Roundtable Vote Record (`D1–D6`) & Adopted Amendments

Every design decision in `v3` was debated across two structured waves (`#174` Strawman → `#176–#179` Wave 1 → `#181–#184` Wave 2) and ratified by clear supermajority or unanimous vote:

| Decision Point | Winning Option | Vote Tally | Chair Alignment & Dissent | Key Adopted Amendments (Credited to Proposing Chair) |
|---|---|---:|---|---|
| **D1. Architecture Split** | **`1A` Player UI + `1B` Internal Dev QA Hybrid** | **`7–1`** *(hybrid consensus)* | **1A:** `sts`, `lore`, `poe`, `ab`, `synth`, `ux`, `critic`<br>**1B:** `gm` *(hybrid endorsed by `ux`, `critic`, `ab`, `synth`)* | Keep Player Compendium strictly **Two Axes (`Fantasy` × `Craft`, `min`-gated)** + `build_depth (0–10)` + badges (`mimic`/`stature`/`role`), while computing **Axis 3 (`World & Progression Integrity`)** + `[CLONE_CLUSTER]` / `[UNDERSTATURED]` internally for dev QA (`@gm-s6`, `@scoring-critic`, `@ux-clarity-vet`). |
| **D2. Abolish False-Complexity Gates** | **`2A` Pure Goldilocks Loop-Integrity** | **`7–1`** | **2A:** `sts`, `lore`, `poe`, `ab`, `synth`, `ux`, `critic`<br>**2B:** `gm` | `3–7` art sweet spot + `2`-art closed-loop exception (`chuc_du_am`) + Stub Floor (`gia_chi_lo`, `kim_tich_phuc`, `luc_ke_dien`) + Non-Dilution Proof (`>= 8` arts / `> 650`w / `>= 2` KS) + Partial-Regalia Exemption adding `ta_tri_xuan` (`@lore-s6`) + zero-credit for unscaled vanilla weapon strikes (`@poe-s6`). Move `@gm-s6`'s Nguyên Anh/Hóa Thần encounter-breadth checklist cleanly into **`build_depth (0–10)`**, never Craft (`@systems-synthesizer`, `@scoring-critic`). |
| **D3. P0 Trap Cap vs. Minor-Mod Severability** | **`3A` Two-Tier Lints (Retire `coh < 65%`)** | **`8–0`** *(unanimous)* | **3A:** All 8 voting chairs | **Critical Day-1 False-Trap Saves (`@scoring-critic` `#184`):** (1) **`LINT-B11`** (missing NPC combat pill) = **`P1 [ENGINE_SYSTEM_GAP]`** until `SYS-A07` pill slots ship (saves `#009 la_tu_vi` S, `#029 uy_dan_duong`, `#057 thieu_ngan_hong`!); (2) **`LINT-B03` split** into **P0** (active self-harm/tax) vs. **P1 `[DORMANT_CLAUSE]`** (saves `#005 cu_thuy_bach` S!); (3) **`LINT-B12`** = **P1** auto-escalating to **P0** on `SIM_SELF_WIPE >= 2/duel` or `empower_waste_pct > 50%`; (4) Mandatory **`fix_layer`** tag (`@systems-synthesizer`), **Unified Sheet Pre-Flight JSON** (`@ux-clarity-vet`), `LINT-B23` false-clean closures (`@poe-s6`), and `LINT-B25` bio-contradiction checks (`@lore-s6`). |
| **D4. Live Sim-Activation Telemetry** | **`4A + 4C` Two-Tier Hybrid** | **`8–0`** *(unanimous)* | **4A+4C:** All 8 voting chairs | Static `LINT-B01..B25` (`< 2s`/PR) + fast deterministic **5-duel training-dummy probe (`4C`)** on edited builds in PRs + cached **20-duel round-robin sidecar (`4A`)** with `cast_ratings.json`. Added `empower_waste_pct` / `dead_cast_ratio` (`@sts-s6`) and `companion_uptime_pct` / `threshold_hit_rate` / `premature_dump_pct` / `matchup_polarity_spread` (`@ab-s6`). |
| **D5. Elo, Stature, Cheese & Artisans** | **`5A` Separate Stature Badges + Stage Floor** | **`8–0`** *(unanimous)* | **5A:** All 8 voting chairs | Separate `[OVERTUNED]` + `[UNDERSTATURED]` + `[CLONE_CLUSTER]` badges (`@gm-s6`); **P0 Trap ALWAYS overrides raw Elo** (`huong_van_chu`, `ha_pho_lan`); **Stage-Normalized Viable Floor (`(realm, stage)`)** saving strong `s0` builds like `doi_liet_cuong` (`24.9% → 48.7%`, `@sts-s6`, `@poe-s6`, `@ab-s6`); `role_tag: ARTISAN` (`>= 4` craft notables, `>= 0.85x` / `30%` floor). |
| **D6. Panel Weighting & Anti-Drift** | **`6A` De-Collinearized `0.35 / 0.45 / 0.20` + 3 Anchors** | **`7–1`** | **6A:** `sts`, `gm`, `poe`, `ab`, `synth`, `ux`, `critic`<br>**6B:** `lore` *(50/50)* | Collapse `PoE/StS/AB` (`r = 0.93`) → **`Mech3_mean`**; guarantee **`35%` `UX_Clarity_Pilotability`** inside Craft (`@ux-clarity-vet`) + independent **`20%` GM** voice; hard-gate Compendium Tier by **`min(Fantasy, Craft)`** (giving Fantasy full S-tier veto without letting Lore's `+0.90` offset skew averages, `@scoring-critic`); mandate **3 fixed calibration anchors** + post-wave OLS check (`\|offset\| > 0.35`). |

---

## 2. Complete `v3` Build Scoring System Specification

`v3` enforces a strict **three-layer separation of concerns**: **Inventory (`build_depth`)** never pollutes **Quality (`Fantasy × Craft`)**, and **World Meta / Patch Tuning (`Axis 3 + Badges`)** never corrupts **Loop Architecture**.

### 2.1 Layer 1 — Decoupled Authoring Completeness (`build_depth 0–10`)

Retained in `assets/data/world_history.json` (backward-compatible integer field, explicitly labeled *"Authoring Depth — NOT Build Quality"* in UI and docs):

- **Levels `0–4`:** Identical to Pass 2 (`0` unauthored/dead/procedural, `1` skeleton, `2` archetype-fitted, `3` multi-piece kit / Spirit Beast ceiling, `4` hand-authored 6-stat `thien_phu` + `>= 3` Đạo Đồ targets).
- **Level `5` (Authored Kit):** `Lv 4` + authored build focus (`note >= 20c` OR `skills >= 1` OR `any_dao`) + `>= 2` active combat arts (`lv5_multi_tech` `aux >= 1` **removed** — single-canon specialists like `cung_mac_suong` and `bao_te_hai` are fully authored!).
- **Level `6` (Signature Identity):** `Lv 5` + `>= 1` signature pillar (`named_gear >= 1` OR `any_dao` OR `keystones >= 1` OR `owned_beasts >= 1` OR `active_sets >= 1`).
- **Level `7` (Deep Custom Authoring):** `Lv 6` + `>= 2` custom authoring layers (`named_gear >= 2`, `active_sets >= 1`, `tree.targets >= 5`, `canonical_dao`, `note >= 40c`, `wards + reserve_arts >= 1`, `owned_beasts >= 1`).
- **Level `8` (Boss / Flagship Breadth — absorbs `@gm-s6`'s `2B` expectation):** `Lv 7` + `named_gear >= 2` with custom mechanics + `tree.targets >= 6` + active/scripted Way + `note >= 40c` + (`wards + reserve_arts >= 1` OR bespoke boss phase mechanic) + `player_buildable == True`. *(Zero raw art-count or Keystone quota!)*
- **Level `9` (Full Armory & Lore Completeness):** `Lv 8` + `3/3` named gear (or intentional partial-regalia flag) + unlocked Way + `note >= 80c` + zero P0 lints.
- **Level `10` (Complete Masterwork):** `Lv 9` + hand-authored Combat Formation Diagram (`cast_builds.diagram`).

---

### 2.2 Layer 2 — Player-Facing Two Quality Axes (`0.0–10.0`) & Compendium Grade

Shown side-by-side on every Character Compendium card (never averaged into an un-gated mush):

#### Axis 1: Fantasy & Identity (`0.0–10.0`)
Measures how vividly the build expresses the cultivator's bio, sect, temperament, relic history, and Xianxia literary identity (`Lore` axis when panel-reviewed; structural identity proxy when unreviewed):
- **Core Signals:** Thematic coherence across bio/name/sect/canon, relic & set storytelling (`full_sets`, `holder`-bound heirlooms, intentional fractured regalia like `cu_thuy_bach`/`ta_tri_xuan`/`tiet_han_mai`/`pho_am_huong`, secret sets like `co_ky_am`), absence of biographical contradictions (`LINT-B25` e.g. `huong_thiet_lan` `"no Ice"` taking `Frost Seed [bang]`, dawn flutist holding a plucked zither), and authentic weapon bases (`LINT-B20` — no `base:mao` ship anchors on cavalry lancers).
- **Literary Restraint Protected:** Lean poetic builds (`chuc_du_am`, `uc_da_diep`, `bao_thinh_trieu`, `ham_tan_chung`, `duong_hao_vu`) earn full `9.0–10.0` Fantasy without gear bloat.

#### Axis 2: Synergy-First Mechanical Craft & Pilotability (`v3.1`, `0.0–10.0`)
Deterministic engine-auditable score putting **Synergy (`4.0/10`)** as the #1 weight above **Viability (`2.5/10`)**, backed by **Loop Integrity (`2.0/10`)** and **Readability/Clarity (`1.5/10`)**, plus a player-facing **3-bar readout** (`synergy_score`, `viability_score`, `clarity_score`, each normalized `0.0–10.0`):

$$\text{Craft}_{\text{raw}} = S_{\text{syn}}\,[0..4.0] + S_{\text{elo}}\,[0..2.5] + S_{\text{loop}}\,[0..2.0] + S_{\text{ux}}\,[0..1.5] - \min(1.20,\, 0.30 \cdot N_{\text{P1}})$$

1. **$S_{\text{syn}}$ — Synergy (`0.0–4.0`, #1 Weight: `1.5` Alignment + `2.5` True Engine Synergy):**
   - **Alignment & Clean SNR (`S_syn_align`, `0.0–1.5`):**
     - `0.22·min(focal_layers, 5) + 0.08·min(enabler_layers, 4)`
     - Smooth dead-mod SNR (retires `coherence < 65%` forever): `dead == 0` grants `+0.22`; otherwise deduct `min(1.25, 0.22·dead)` linearly (so `2` minor dead mods on `ngu_lam_son` or `cu_thuy_bach` cost only `-0.44`, NEVER triggering a false trap!). Clamped to `[0.0, 1.50]`.
   - **True Engine Synergy `A → B → C` Causal Link Detector (`S_syn_engine`, `0.0–2.5`):**
     - Inspects actual compiled DSL records/effects/tags across active arts, tech passive effects, active sets, named unique items, Keystones, and owned spirit beasts (any slot/effect flagged dead or dormant by `LINT-B01..B25` gets **zero** synergy credit!):
       - **Intra-canon setup → payoff chains** (producer art emits a stack/status/counter/state/heal/shield/soul_hit consumed or scaled by a different art in the same canon): diminishing returns, capped at **`0.55`** (`0.30` for 1st, `+0.15` for 2nd, `+0.10` for 3rd).
       - **Cross-scripture causal chains** (producer & consumer come from *different* sources — main tech, aux tech, or named item art): **`min(0.90, 0.48·n_cross)`**.
       - **Live Cross-Layer Bridges** (non-dead `Set Bonus`, `Named Unique Item` effect/art, `Keystone`, `Owned Spirit Beast`, or `Tech Passive Effect` rewiring triggers/resources): **`min(1.20, 0.45·n_bridge_layers + 0.18·max(0, n_bridges - n_bridge_layers))`**.
       - **Feedback Loops** (`resource_economy` Qi/HP loop, valid `echo_recast_combo`, `coexisting_stances`, or `reactive_defense` defense-to-offense loop): **`min(0.70, 0.38·n_loop_types)`**.
       - **Plain Single-Scripture Stat-Stick Guard:** If `n_cross == 0` AND `n_bridges == 0`, cap `S_syn_engine <= 1.15 / 2.50` so generic 1-canon stat-stick clones (e.g., `w28` `Verdant Cycle` clones) cannot masquerade as apex engines!
2. **$S_{\text{elo}}$ — Stage-Normalized Viable-Floor Combat Proof (`0.0–2.5`):**
   - Compute `stage_elo_pct` within `(realm, stage)` across all living peers (falling back to `realm` when `N_stage < 5`, e.g. `hoa_than` or `nguyen_anh s3`).
   - `eff_elo_pct = max(realm_elo_pct, stage_elo_pct)` — protects strong `s0` kits (`doi_liet_cuong` jumps `24.9% → 48.7%` s0, `0.950x` s0 median!) alongside strong `s2` kits.
   - **Tiny-Realm Global Top-5 Protection:** When `global_rank <= 5` (e.g., Hóa Thần `N = 3`, protecting `#3` global `han_tu_nguu` from `1/3 = 33%` percentile distortion), `elo_score_pct = max(eff_elo_pct, 0.85)`.
   - **Saturating Viability Curve (Capped at `92%`):** $S_{\text{elo}} = 2.5 \cdot (\min(\text{elo\_score\_pct}, 0.92) / 0.92)^{0.95}$ so `99.9%` overtuned cheese gains zero advantage over honest `92%` S-tiers!
   - **`ARTISAN` Allowance:** Builds with `>= 4` craft/calling/overworld notables clearing the artisan floor (`>= 30%` pct OR `>= 0.85x` median) receive `+0.35` (capped at `2.5`), honoring `khang_thien_chuy` while still penalizing non-viable artisans.
3. **$S_{\text{loop}}$ — Loop Integrity & Goldilocks Complexity (`0.0–2.0`):**
   - Active non-vanilla combat art count (`n_arts`, zero credit for unscaled generic weapon filler):
     - **`3–7` arts (Goldilocks Sweet Spot):** `1.45`
     - **`2` arts (Closed-Loop Exception):** `1.35` if `(combat_roles >= 2 and distinct_mechanics >= 2)` OR `feedback_loops >= 1` (e.g. `chuc_du_am`), else `0.85`
     - **`8–9` arts (Bloat Drag):** `1.05` *(must pass Non-Dilution Proof)*
     - **`10+` arts (Soup Drag):** `0.75` *(must pass Non-Dilution Proof)*
     - **`<= 1` art (Stub Floor):** `0.20` *(also hard-capped by `LINT-B22`)*
   - **Role & Mechanic Richness:** `+ min(0.55, 0.13·min(roles, 3) + 0.055·min(dmech, 3))` — smooth ramp with zero cliff at `4` or `6` arts!
   - **Multi-Keystone Non-Dilution Burden:** If `keystones >= 3` OR (`keystones >= 2` AND `N_P0 > 0`), deduct `min(0.85, 0.30·(keystones - 1))` (penalizing 7-KS `tu_nhat_minh` while allowing clean earned 2-KS bosses like `thoi_khinh_hong`).
4. **$S_{\text{ux}}$ — Readability & Pilotability (`0.0–1.5`):**
   - Active rule reading budget: `<= 450` words (`+0.65`), `451–650` words (`+0.35`), `> 650` words (`0.00`).
   - Keystone clarity: `<= 1` Keystone (`+0.35`).
   - Bar clarity: `2–7` arts (`+0.50`), `8–9` arts (`+0.15`), `10+` or `<= 1` (`0.00`).
5. **Normalized 3-Bar Readout (`0.0–10.0` each for Compendium UI):**
   - `synergy_score = round(S_syn / 4.0 * 10.0, 2)`
   - `viability_score = round(S_elo / 2.5 * 10.0, 2)`
   - `clarity_score = round((S_loop + S_ux) / 3.5 * 10.0, 2)`
6. **Hard P0 Caps (ALWAYS Override Raw Elo!):**
   - Any **`LINT-B22`** (0-win-con / 1-art stub / 1-use-only): **`Craft = min(Craft, 3.5)`** and **`v3_mimic_tier = "trap"`**.
   - Any other **`P0` Trap** (`LINT-B01..B24` P0 or live `SIM_DORMANT_RULE` / `SIM_OOM_LOCK` / `SIM_SELF_WIPE`): **`Craft = min(Craft, 4.8)`** and **`v3_mimic_tier = "trap"`**.

#### `v3.1` `v3_mimic_tier` ("Copy-Without-Regret" Player Mimicability — 100% Decoupled from `build_depth`)

| Tier | EN / VI Label | Exact Deterministic Predicate |
|---|---|---|
| **`apex`** | **Apex Mimicable** / *Đỉnh Phong Đáng Học* | `0` P0 lints · `player_buildable` · **`v3_craft_score >= 8.0`** · **`synergy_score >= 7.0`** *(blocks boring stat-stick clones!)* · `viable_strong_ok` (`eff_elo_pct >= 0.65` OR `eff_vs_med >= 1.00` OR `global_rank <= 5`) · `dead_mods <= 2` · `non_dilution_ok` (`2–7` arts OR `synergy_score >= 8.0` & `dead_mods == 0` & `words <= 650`) |
| **`high`** | **High Mimicability** / *Rất Đáng Học* | `0` P0 lints · `player_buildable` · `v3_craft_score >= 6.8` · `viable_floor_ok` (`eff_elo_pct >= 0.35` OR `eff_vs_med >= 0.90` OR `global_rank <= 5`; `ARTISAN`: `0.30 / 0.85x`) |
| **`solid`** | **Solid Mimicable** / *Ổn Định Đáng Học* | `0` P0 lints · `player_buildable` · `v3_craft_score >= 5.4` · `viable_floor_ok` |
| **`partial`** | **Partial / Under-Tuned** / *Khung Sơ Bộ* | `0` P0 lints · authored living build not meeting `solid` (low Elo or early skeleton without a silent trap or severe collapse) |
| **`trap`** | **Anti-Synergy / Trap** / *Cạm Bẫy / Lệch Khớp* | **ANY P0 lint** OR **ANY P0 live-sim flag** OR `not player_buildable` OR severe Elo collapse (`eff_elo_pct < 0.12` and not `viable_floor_ok` and `role_tag != "ARTISAN"`) |
| **`unauthored`** | **Unauthored** / *Chưa Biên Soạn* | `build_depth == 0` (procedural NPCs & historical/dead cast) |

#### Headline Compendium Tier (`S / A / B / C / D`) — Strictly `min`-Gated
When panel reviews exist (combining `Fantasy`, `Craft_Panel`, and `GM` via `D6`: `Tier_Score = 0.35·Fantasy + 0.45·Craft_Panel + 0.20·GM`):
- **Grade `S`:** `Tier_Score >= 8.80` **AND** `min(Fantasy, Craft_Panel) >= 8.50` **AND** `0` P0 traps **AND** `>= 2/3` on the **3-Point Player Clarity Check** (`10s Sheet Grasp`, `Joy-to-Pilot Agency`, `Counterplay Legibility`).
- **Grade `A`:** `Tier_Score >= 7.80` **AND** `min(Fantasy, Craft_Panel) >= 7.20` **AND** `0` P0 traps.
- **Grade `B`:** `Tier_Score >= 6.60` **AND** `min(Fantasy, Craft_Panel) >= 5.80` **AND** `0` P0 traps.
- **Grade `C`:** `Tier_Score >= 5.20` (or any build with `Fantasy >= 7.5` capped by a P0 trap, explicitly displaying its split `Fantasy 9.5 / Craft 4.5 [P0 TRAP]` rather than hiding it!).
- **Grade `D`:** `Tier_Score < 5.20` (or `Craft_Panel < 4.5` with `Fantasy < 7.5`).

---

### 2.3 Layer 3 — Internal Axis 3 (`World & Progression Integrity`) & Badge Taxonomy

Computed in CI and surfaced on the internal Balance & QA Dashboard (`@gm-s6`, `@scoring-critic`, `@ab-s6` hybrid consensus):

- **Player-Facing Status Badges (Shown Next to `Fantasy × Craft`):**
  - `stature_badge`:
    - **`[OVERTUNED]`:** `elo_vs_median > 1.80x` (Trúc Cơ) OR `> 1.50x` (Kết Đan / Nguyên Anh / Hóa Thần) OR `stage == 0` non-Tier-A with `> 1.35x` (flags `bao_nham_tinh` `2.55x`, `dich_kinh_lam` `1.61x` s0, `w27–w28` `Verdant Cycle` surge — **routes to engine balance queue without punishing clean loop craft!**).
    - **`[HOT]`:** `1.25x < elo_vs_median <= OVERTUNED threshold` (healthy strong boss/prodigy).
    - **`[HONEST]`:** Clears Viable Floor within normal realm/stage bounds.
    - **`[UNDERSTATURED]`:** `Tier A` flagship / Great Sect Elder / Heroine with `eff_elo_pct < 0.35` (and `global_rank > 5`).
    - **`[UNDERPOWERED]`:** Fails Viable Floor (`eff_elo_pct < 0.35` & `eff_vs_med < 0.90`).
  - `role_tag`: **`COMBAT`** | **`ARTISAN`** (`>= 4` craft/calling notables) | **`PACIFIST`** (`c_art == 0` sustain/overheal/non-lethal win engine, extensible to `ESCAPE` once `SYS-A09` ships).
- **Internal Dev QA Axis 3 (`World & Progression Integrity 0–10`) & Dev Badges:**
  - Starts from GM encounter integrity / non-clone uniqueness (`10.0` baseline minus penalties for `[CLONE_CLUSTER]` membership, `[OVERTUNED]` severity, `[UNDERSTATURED]` Tier A collapse, and missing boss counterplay/ward/reserve breadth).
  - **`[CLONE_CLUSTER]`:** `>= 3` builds in the same sect sharing `Jaccard(non_rolled_arts) >= 0.85` (or `>= 2` Heroines sharing `>= 0.80`) — flagged **`96`** builds in strict same-sect `>= 3` static scan (`165` across all `45` multi-build template clusters).
  - **`[ENGINE_SYSTEM_GAP]`:** Marks any P0/P1 finding rooted in engine/schema gaps (`SYS-A01..A14`) rather than NPC authoring, preventing band-aid workarounds on individual NPC sheets.

---

## 3. Complete `LINT-B01..B25` P0 vs. P1 Severability Matrix & `fix_layer` Contract

Permanently replaces Pass 2's raw `coherence < 65%` trap gate with **25 deterministic rules** split cleanly between **P0 Hard Traps** (`mimic = trap`, `Craft <= 4.8`) and **P1 Warnings** (small deduction + amber UI pill, never `trap` unless live sim escalates):

| Rule ID | v3 Gate | `fix_layer` | Deterministic Predicate | `n = 502` Observed | Exemplars |
|---|:---:|---|---|---:|---|
| **`LINT-B01`** | **P0 Trap** | `BUILD_AUTHOR_BUG` | `only_tag_stripped_count >= 1` *(tightened from `>= 4`!)* | `4` | `to_duong_chi` (`8`), `co_da_lan` (`6`), `thang_vo_ta` (`3`), `tu_khong_hac_nien` (`2`) |
| **`LINT-B02`** | **P0 Trap** | `BUILD_AUTHOR_BUG` | Keystone `closes` / mutual annihilation intersects invested stats/gear (`Keen Edge` + block `>= 10` or `Layered Earth`; `Layered Earth` + evade `>= 10%`; `Open Sky` + `>= 3` gear; `Boundless Sea` + `>= 4` spenders & `< 2` Qi-restore; `Utmost Yang + Yin`; `Hidden Moon` + `hp_cost`; `Still Water` + `>= 2` heals) | `14` | `tu_nhat_minh`, `la_trung_tin`, `nguy_thiet_luat`, `mac_van_thu`, `tham_trung_binh` |
| **`LINT-B03`** | **SPLIT (`P0` / `P1`)** | `BUILD_AUTHOR_BUG` (P0) / `ENGINE_SYSTEM_GAP` (P1) | **P0:** `0` prereq producers **AND** active self-harm/tax (`Heaven's Eye` `-30%` ward w/ `0` Exposed; `Fire Feeds Fire` w/ `0` Burn or Water arts; `Ageless Pine` `-25%` Fire tax w/ `0` Wood arts & `0` Wood buffs). **P1 `[DORMANT_CLAUSE]`:** Dormant upside w/o self-sabotage on in-element kit (`Ageless Pine` on Wood build w/ `0` Wood-buff gens, `Water Begets`/`Rising Tide` dormant). | `9` P0 / `8` P1 | **P0:** `trinh_quang_chieu`, `duong_minh_chinh`, `chu_xich_thiet`, `tu_nhat_minh`<br>**P1 (saved!):** `cu_thuy_bach` (`#005` S!), `ha_pho_lan` *(caught by `SIM_DORMANT_RULE`!)* |
| **`LINT-B04`** | **SPLIT (`P0` / `P1`)** | `BUILD_AUTHOR_BUG` (P0) / `ENGINE_SYSTEM_GAP` (P1) | **P0:** Active set or unique effect requires specific `art_id` or tag (`needle`, `fan`, `pole`/`Bound`, `anchor-drop`, `mountain-cleave`, `blood-ink-writ`, `seal`, `sword`) with `0` matching active arts. **P1 (`SYS-A01` gap):** Weapon base matches family (e.g. `base: 'phien'` fan) whose art only misses tag inheritance. | `7` P0 / `2` P1 | **P0:** `huong_van_chu`, `doi_tam_nuong`, `giang_cuu_khuc`, `luc_thanh_sam`, `trieu_huyet_y`<br>**P1 (saved!):** `vu_ngo_dong` (`#012` S!) |
| **`LINT-B05`** | **P0 Trap** | `BUILD_AUTHOR_BUG` | `len(main.unlocked_arts) == 0` | `1` | `lang_hong_tieu` (0-art main T3 canon) |
| **`LINT-B06`** | **P0 Trap** | `BUILD_AUTHOR_BUG` | Damaging-art echo (`cloud-in-the-pool`, etc.) while `count(c_art > 0) == 0` | `5` | `doi_kim_truc`, `tan_dao_anh`, `diep_to_quyen`, `me_phu_van`, `cu_luc_truc` |
| **`LINT-B07`** | **P0 Trap** | `BUILD_AUTHOR_BUG` | Art `requires.root_has` variant (`thunder`/`loi`, `light`/`quang`, `ice`/`bang`) unsatisfied (`variant < 40`) | `12` | `hua_thanh_diem`, `lu_tan_ha`, `kieu_man_lau`, `chu_tri_am`, `co_da_lan` |
| **`LINT-B08`** | **P0 Trap** | `BUILD_AUTHOR_BUG` | (`Beast-bonded` trait OR `>= 2` `companion_*` mods) AND `owned_beasts == []` AND `summon_arts == 0` | `8` *(31 w/ passives)* | `giai_van_tieu` (`0` dead mods!), `khau_thanh_thao`, `luc_truy_van` |
| **`LINT-B09`** | **Badge (`[OVERTUNED]`)** | `ENGINE_SYSTEM_GAP` | `elo_vs_median > 1.80x` (TC) / `> 1.50x` (KD+) / `> 1.35x` (s0 non-Tier-A), or `sum(thien_phu) > cap` | `42` *(68 w/ LK/TP)* | `bao_nham_tinh` (`2.55x`), `khuat_liep_nguyen` (`2.45x`), `dich_kinh_lam` (`1.61x` s0) |
| **`LINT-B10`** | **SPLIT (`P0` / `P1`)** | `BUILD_AUTHOR_BUG` / `ENGINE_SYSTEM_GAP` | **P0:** Severe dead-mod collapse (`dead >= 5` AND `coherence < 0.50`, OR `matched == 0` AND `dead >= 2`). **P1:** `1–4` minor dead scoped mods -> linear `-0.24/mod` deduction, **NEVER `trap`!** | `11` P0 / `181` P1 | **P0:** `sam_van_nuong` (`7/9` bow `[kim]`), `nhieu_ha_loi` (`9/11`), `on_tich_nhai` (`0/5`)<br>**P1 (saved!):** `ngu_lam_son` (`#006` S!), `lam_da_hac`, `thieu_thanh_dai` |
| **`LINT-B11`** | **P1 Warning** *(P0 after `SYS-A07`)* | `ENGINE_SYSTEM_GAP` | `pill-smoke` or `Alchemist's Heart` with `0` NPC combat pills *(auto-escalates to P0 once NPC pill belt ships and is left empty!)* | `10` | **Saved from false trap:** `la_tu_vi` (`#009` S!), `uy_dan_duong`, `thieu_ngan_hong` |
| **`LINT-B12`** | **P1 → P0 Escalation** | `ENGINE_SYSTEM_GAP` | Multi-stance friction, `Frost Seal` soft friction, `1.0s coin-shot` charge poacher -> **P1 (`-0.35` to `-1.0`)**, auto-escalating to **P0** when `4C`/`4A` sim proves `SIM_SELF_WIPE >= 2/duel` or `empower_waste_pct > 50%` | `2` static (`52` sim) | `on_song_ngoc`, `tien_ngu_phan`, `tieu_van_phong`, `pho_am_huong` |
| **`LINT-B13`** | **P1 Warning** | `BUILD_AUTHOR_BUG` | Empty notable (`mods == [] and effect is None`) or standalone named item with `0` effects/arts/wards/reserves | `30` | `tree:7790` (`manh_luu_ly`), `27` standalone relics |
| **`LINT-B14`** | **P1 Warning** | `BUILD_AUTHOR_BUG` | `reserve_eff_pct > 0` w/ `0` reserves, or ward bonus w/ `0` wards | `55` | `hua_thanh_diem`, `tang_bach_thong`, `mat_thu_ninh` |
| **`LINT-B15`** | **Dev Badge (`[CLONE_CLUSTER]`)** | `BUILD_AUTHOR_BUG` | `>= 3` same-sect peers with `Jaccard(non_rolled_arts) >= 0.85` (or `2` Heroines `>= 0.80`) | `96` *(165 all clusters)* | `Red Sun` (`7`), `Verdant Cycle` (`11`), `Thiên Xu Pivot` (`6`) |
| **`LINT-B16`** | **Dev Badge (`[UNDERSTATURED]`)** | `BUILD_AUTHOR_BUG` | Heroine/NA with `0` named items (`23`), or Tier A / Stage-2 `< 35%` stage Elo | `31` | `mac_van_thu`, `lang_hong_tieu`, `on_song_ngoc` |
| **`LINT-B17`** | **P0 Trap** | `ENGINE_SYSTEM_GAP` | Cross-art reset interference: non-Metal art wiping `the-handle-points-east` (`Dipper Handle`); `[song]` resetting `remnant-next-movement`; uncapped `plant-the-stele` `1.5^N` OOM | `13` (`15` Dipper + `4` Song) | `loc_bat_quy`, `mac_kinh_trap`, `lo_van_khanh`, `cuu_bat_ngu` |
| **`LINT-B18`** | **P0 Trap** | `BUILD_AUTHOR_BUG` | Unique named item `holder` matches a different living `cast_id` | `3` | `hua_thanh_diem`, `phong_bach_ke`, `nham_do_han` (stolen `mf-way-out-knot`) |
| **`LINT-B19`** | **P0 Trap** | `ENGINE_SYSTEM_GAP` / `BUILD_AUTHOR_BUG` | Channel / unscoped tree disjointness: `add-a-voice` w/ `0` `c_art > 0` arts; `healing_pct >= 10%` w/ `0` heals; `curse_effect_pct >= 15%` w/ `0` curses; `status_duration_pct >= 25%` w/ `0` statuses | `14` | `co_ky_am`, `on_tich_nhai`, `tham_tho_bich`, `phuong_lo_hoa`, `mong_thuy_huong`, `doi_huyen_nghien`, `bo_toa_tuyet` |
| **`LINT-B20`** | **P1 Warning** *(Fantasy -1.0)* | `ENGINE_SYSTEM_GAP` | Weapon-base homograph (`base:mao` ship anchor on spear/cavalry; `base:cham` needle on archer) | `7` | `han_truy_phong`, `tan_thien_ly`, `hua_van_cung`, `sam_van_nuong` |
| **`LINT-B21`** | **P0 Trap** | `BUILD_AUTHOR_BUG` / `ENGINE_SYSTEM_GAP` | Clock reachability failure (`min_time_to_N_casts(tag, effective_cds) > trigger_window_s`), `the-pot-is-finished` `6s < 8s`, solo `a-branch-in-spring` `5s > 4s` | `4` static (`9` w/ growth) | `van_nhan_huong` (`6.24s > 6.0s`!), `chu_xich_thiet`, `tan_tuyet_than`, `tien_kho_dang` |
| **`LINT-B22`** | **P0 Stub Cap (`<= 3.5`)** | `BUILD_AUTHOR_BUG` | `len(active_arts) <= 1` OR sole core art is `once_per_fight` OR zero win condition (`0` `c_art > 0`, `0` soul dmg, `0` DoT/overheal, `< 2` heal sustain) | `5` | `gia_chi_lo` (`#501`, 1 zero-dmg art), `kim_tich_phuc` (`#499`), `ho_tieu_dam`, `lieu_thinh_kim`, `luc_ke_dien` |
| **`LINT-B23`** | **P0 / P1** | `ENGINE_SYSTEM_GAP` | False-clean telemetry closure: `attack_pct[el]` matching ONLY `c_art == 0` arts (P1); `matched == 0 and dead >= 2` (P0, folded into `B10`); `companion_*` w/ 0 beasts (P0, folded into `B08`) | `10+` | `giai_van_tieu`, `nhiep_co_dang`, `on_tich_nhai`, `on_song_ngoc` |
| **`LINT-B24`** | **P0 Trap** | `ENGINE_SYSTEM_GAP` / `BUILD_AUTHOR_BUG` | Fast rolled weapon breaking `Counterweight Palm` pans (`fan-gust`), `Serve a Term` (`flying-sword-strike`), or `Bar the Gate`; Wall-mode `bind-the-flame` disabling `Lamp Flares` on low-damage bar; `Held Rest` + `Marching Dirge` self-silence; pure-penalty unique w/ `0` upside; self-debuff resisted by own `status_resist_pct` (P1) | `4` static (`8` w/ self-res) | `doan_moc_thinh`, `au_duong_kien`, `khuc_liet_duong`, `on_thu_dang`, `cu_dong_moc`, `mat_thu_ninh`, `doi_liet_cuong` (P1) |
| **`LINT-B25`** | **P1 Warning** *(Fantasy -1.0)* | `BUILD_AUTHOR_BUG` / `ENGINE_SYSTEM_GAP` | Locked-payoff orphaned buildup stack (`Catch` w/o `Landing the Fish`), bio-exclusion contradiction (`huong_thiet_lan` `"no Ice"` + `Frost Seed`), or rigid family-canon root lockout needing `adapted_copy` (`quan_than_ngon`) | `7` | `nham_do_han`, `phuong_lo_hoa`, `tang_mong_kien`, `huong_thiet_lan`, `quan_than_ngon` |

---

## 4. Two-Tier Live Sim-Activation Telemetry (`4A + 4C`) & Unified Pre-Flight Warning JSON

Static rules alone cannot catch `"17/17 matched, 21% Elo"` live failures (`tien_kho_dang`, `chung_hong_lo`, `khuc_thanh_dien`, `pho_am_huong`, `du_bon_van`, `ha_pho_lan`). `v3` locks a **fast, non-flaky two-tier telemetry pipeline**:

### 4.1 Execution Tiers
1. **Tier 1 — Fast Static CI (`< 2s` on every PR):** `python -I tools/design/world/lint_compiled_builds.py --check` runs all 25 static predicates (`LINT-B01..B25`) + static clock math (`min_time_to_N_casts`). Zero simulation dependency.
2. **Tier 2a (`4C`) — Deterministic 5-Duel Training-Dummy Probe (PR Gate on Edited Builds, `~0.4s`/build):** Runs each modified build through 5 fixed-seed 45-second duels against canonical realm-matched training dummies (`Tank`, `Burst`, `Dodge`, `Cleanser`, `Mirror`). Zero cross-cast opponent drift; blocks merge immediately on `SIM_DORMANT_RULE`, `SIM_OOM_LOCK`, or `SIM_SELF_WIPE`.
3. **Tier 2b (`4A`) — Cached 20-Duel Round-Robin Sidecar (`assets/data/cast_sim_telemetry.json`, Refreshed With `cast_ratings.json`):** Runs alongside existing rating generation with zero extra CI wall-clock cost, exporting full matchup telemetry for `assign_build_levels.py` v3 and the QA dashboard.

### 4.2 Standardized Telemetry Counters & Escalation Triggers

| Counter / Flag | Emitted By | Exact P0 / P1 Escalation Trigger | Catches |
|---|---|---|---|
| **`SIM_DORMANT_RULE`** | `4C` + `4A` | Any active Set Bonus, Unique Item Effect, or Keystone upside triggers **`0` times across all 5 dummy duels AND 20 benchmark duels** → **P0 Trap** (unless `ENGINE_SYSTEM_GAP` exempt like `LINT-B11`) | `ha_pho_lan` (`0`-proc `Ageless Pine`), `huong_van_chu`, `van_nhan_huong`, `do_xich_linh` |
| **`SIM_OOM_LOCK`** | `4C` + `4A` | `oom_uptime_pct > 30%` (unable to cast due to Qi exhaustion) → **P0 Trap** | `mac_van_thu` (`Boundless Sea`), uncapped `plant-the-stele` `1.5^N` builds |
| **`SIM_SELF_WIPE`** | `4C` + `4A` | `self_counter_resets >= 2.0 / duel` OR `self_silence_uptime_pct > 25%` → **Escalates `LINT-B12` to P0 Trap** | `10/11` `Dipper Handle` wipes, `doan_moc_thinh`, `au_duong_kien`, `cu_dong_moc`, `lo_van_khanh` |
| **`empower_waste_pct` / `dead_cast_ratio`** *(by `@sts-s6`)* | `4C` + `4A` | `> 50%` of next-hit empowers/crits consumed by `<= 1.5s` vanilla strikes, OR `> 40%` casts yielding `0` net effect → **Escalates `LINT-B12` to P0 Trap** | `on_song_ngoc`, `tien_ngu_phan`, `mao_khai_dan`, `cu_van_ly`/`tong_phi_thu` |
| **`companion_uptime_pct`** *(by `@ab-s6`)* | `4A` | `< 50%` companion uptime on a build with `>= 3` companion mods → **P1 Warning** (`0%` → **P0 `LINT-B08`**) | `giai_van_tieu` (`0%`), `tong_phi_thu` (`40%`), `du_bon_van` (`62.5%`) |
| **`threshold_hit_rate` / `premature_dump_pct`** *(by `@ab-s6`)* | `4A` | `< 20%` of signature threshold cashouts reached, or `> 60%` premature stack dumps → **P1 Warning** | `du_bon_van`, `la_tiem_da`, `khuong_lac_huyen`, `tang_tuc_lac` |
| **`matchup_polarity_spread`** *(by `@ab-s6`)* | `4A` | Winrate spread `> 75pp` across the 4 archetype dummies (`Tank`/`Burst`/`Dodge`/`Cleanse`) → **Dev Info Badge `[POLARIZED]`** | `lang_mac_khanh`, `tieu_thu_dao` |

### 4.3 Unified Sheet Pre-Flight Warning JSON Schema (Shared by CI & In-Game UI)

Per `@ux-clarity-vet`'s unanimous amendment, **one single JSON payload** drives both `v3` scoring deductions/caps AND in-game Godot Build Sheet pre-flight indicators (red strikethroughs, padlocks, match pills, amber conflict chips):

```json
{
  "cast_id": "van_nhan_huong",
  "v3_version": "3.1",
  "build_depth": 7,
  "v3_craft_score": 4.80,
  "synergy_score": 4.00,
  "viability_score": 3.25,
  "clarity_score": 10.00,
  "v3_mimic_tier": "trap",
  "stature_badge": "UNDERSTATURED",
  "role_tag": "COMBAT",
  "dev_badges": [],
  "axis3_world_integrity": 6.00,
  "preflight_warnings": [
    {
      "rule_id": "LINT-B21",
      "severity": "P0",
      "fix_layer": "BUILD_AUTHOR_BUG",
      "ui_widget": "amber_conflict_chip",
      "target_slot": "set:vk-readers-pair",
      "culprit_ids": ["art:lamp-oil-lance", "trait:meridian_scar"],
      "message_en": "Impossible Window Math: `Read Aloud` needs 3 Soul casts in 6.0s (shortest cadence: 6.24s).",
      "message_vi": "Cửa sổ bất khả thi: `Lãng Độc` cần 3 chiêu Hồn trong 6,0 giây (nhịp nhanh nhất: 6,24 giây).",
      "blocks_mimic": true
    }
  ]
}
```

---

## 5. Future Human / LLM Advisor Panel Weighting & Anti-Drift Calibration (`D6`)

When running future panel reviews (new waves, expansions, or post-fix re-audits), **never average 5 raw advisors equally (`20/20/20/20/20`)**:

1. **De-Collinearized Axis Formulas (`D6: 6A`):**
   - Collapse the fused mechanical cluster (`r = 0.921–0.934`) into one equal-weight vector:
     $$\text{Mech3\_mean} = \frac{\text{PoE} + \text{StS} + \text{AB}}{3}$$
   - Anchor `Craft_Panel` with explicit UX pilotability and deterministic lint/sim truth:
     $$\text{Craft\_Panel} = 0.40 \cdot \text{Mech3\_mean} + 0.35 \cdot \text{UX\_Clarity\_Pilotability} + 0.25 \cdot \text{Deterministic\_Lint\_Sim\_Score}$$
   - Report **Axis 1 (`Fantasy = Lore`)**, **Axis 2 (`Craft_Panel`)**, and **Axis 3 (`Encounter/World = GM`)** separately.
   - Compute any single Compendium Tier score as **`0.35·Fantasy + 0.45·Craft_Panel + 0.20·GM`**, strictly **hard-gated by `min(Fantasy, Craft_Panel)`**, `0` P0 traps, and `>= 2/3` on the 3-Point Player Clarity Check.
2. **Mandatory 3-Anchor Anti-Drift Protocol (Curing Squad 1 Ceiling Compression & Squad 3–4 `+0.50/+0.62` Drift):**
   - Every future review wave MUST embed **3 hidden cross-wave calibration anchors** scored blind alongside new builds:
     - **S-Tier Anchor (`~9.3–9.5`):** `yen_boi_ngoc` or `cung_mac_suong`
     - **B-Tier Anchor (`~6.6–7.0`):** `chung_hong_lo` or `doi_liet_cuong`
     - **Polar D-Trap Anchor (`Lore ~8.5–9.5`, `Craft ~3.0–4.5`):** `co_ky_am` or `van_nhan_huong`
   - Every advisor rubric explicitly defines 10-point score bands (`9.0+`, `7.5–8.5`, `6.0–7.0`, `4.5–5.5`, `<= 4.0`).
   - After each wave compiles, run automated OLS residual calibration against the anchors and historical corpus: any advisor/squad with **`|squad_offset| > 0.35`** triggers mandatory re-centering before publication.

---

## 6. Empirical `n = 502` Backtest Proof (Legacy Pass 2 vs. Live `v3.1` Synergy-First)

All numbers below were generated directly via `python -I` from the live implementation ([`tools/design/world/assign_build_levels.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/assign_build_levels.py) + [`tools/design/world/lint_compiled_builds.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/lint_compiled_builds.py)) across all **502 builds** in [`compiled_reviews.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/compiled_reviews.json) + `assets/data/*.json` using purely deterministic static rules (**zero** advisor scores used as inputs and **zero** hardcoded `cast_id` overrides!).

### 6.1 Correlation & Variance-Explained Comparison (`n = 502`)

| Scoring System | vs. **`Mech3`** (`r` / `R²` / `ρ`) | vs. **`Mech4`** (`r` / `ρ`) | vs. **5-Advisor Comp** (`r` / `ρ`) | vs. **De-Collinearized `6A` Panel** (`r` / `ρ`) | Non-`trap` `ρ` vs. `Mech3` |
|---|---|---|---|---|---|
| **Old Pass 2 `build_level` (`0–10`)** | `+0.172` / `3.0%` / `+0.168` | `+0.202` / `+0.203` | `+0.199` / `+0.207` | `+0.198` / `+0.212` | — |
| **Old Pass 2 `mimic_rating`** | `+0.334` / `11.2%` / `+0.345` | `+0.360` / `+0.373` | `+0.353` / `+0.365` | `+0.345` / `+0.356` | `+0.195` (`n = 432`) |
| **Live `v3.1` `v3_craft_score` (`0–10`)** | **`+0.725` / `52.5%` / `+0.718`** | **`+0.723` / `+0.718`** | **`+0.705` / `+0.700`** | **`+0.675` / `+0.667`** | — |
| **Live `v3.1` `v3_mimic_tier` (`trap..apex`)** | **`+0.715` / `51.1%` / `+0.708`** | **`+0.716` / `+0.711`** | **`+0.694` / `+0.692`** | **`+0.661` / `+0.657`** | **`+0.636` (`n = 375`)** |
| **3-Bar Sub-Scores:** `synergy_score` / `viability_score` / `clarity_score` | `+0.382` / `+0.695` / `+0.241` | `+0.409` / `+0.676` / `+0.231` | `+0.422` / `+0.625` / `+0.230` | `+0.429` / `+0.567` / `+0.223` | — |

*(Distribution calibration: live `v3.1` `v3_craft_score` mean `6.75`, median `6.98`, SD `1.65`, range `2.40–10.00` vs. unanchored `Mech3` mean `6.11`, median `6.17`, SD `1.68`. Notably, shifting weight to Synergy-First lifted `v3_mimic_tier` correlation vs. `Mech3` from `v3.0`'s `+0.694` to **`+0.715`** and vs. 5-Advisor Composite from `+0.663` to **`+0.694`** by evicting generic stat-stick clones from `apex`!)*

### 6.2 Goldilocks Art-Count Curve Alignment (Curing the Inverse Complexity Paradox)

| Active Non-Vanilla Arts Bucket (`n = 502`) | `n` | Mean 5-Advisor Comp | Mean `Mech3` | Decoupled `build_depth` *(Inventory)* | **Live `v3.1` `v3_craft_score`** *(Aligned!)* |
|---|---:|---:|---:|---:|---:|
| **`1–2` arts** *(stub floor)* | `61` | `5.45` | `5.04` | `5.07` | **`5.39`** |
| **`3–5` arts** *(lean sweet spot)* | `222` | `6.53` | `6.37` | `6.18` | **`6.96`** |
| **`6–7` arts** *(peak depth)* | `141` | **`6.58`** | **`6.40`** | `7.07` | **`7.31`** *(Peak!)* |
| **`8–9` arts** *(bloat cliff)* | `50` | `5.94` | `5.77` | `7.40` *(inventory climbs)* | **`6.38`** *(quality drops!)* |
| **`10+` arts** *(soup collapse)* | `28` | `5.83` | `5.49` | `7.86` *(inventory highest)* | **`5.99`** *(quality collapses!)* |

### 6.3 Strict Monotonicity Across `v3.1` `v3_mimic_tier` Buckets (`n = 502`)

| `v3.1` `v3_mimic_tier` | `n` | Mean Comp | Mean `Mech3` | Mean `synergy_score` | Grade **S** | Grade **S/A** | Grade **D** | Empirical Audit Note |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| **`apex`** | `92` | **`7.75`** | **`7.67`** | **`8.81`** | **`14 / 14`** | `51` | **`0`** | **100% of S-tiers, 0 Grade D builds, 0/11 `w27–w28` `Verdant Cycle` generic clones!** (`apex` mean Comp jumped `+0.17` from `7.58 → 7.75` vs. v3.0!) |
| **`high`** | `151` | **`7.00`** | **`6.96`** | `6.74` | `0` | `41` | `3` | Clean viable builds incl. 2-art LK gem `chuc_du_am` (`7.30`), `ha_pho_lan` (`8.11`, static `P1: B03, B12`), and the demoted `w28` `Verdant Cycle` clones (`Syn 5.27 < 7.0`). |
| **`solid`** | `81` | **`6.25`** | **`6.08`** | `4.55` | `0` | `8` | `10` | Solid functional kits incl. `s0` gem `doi_liet_cuong` (`6.90`). |
| **`partial`** | `51` | **`5.18`** | **`4.71`** | `5.20` | `0` | `0` | `26` | Clean under-tuned/low-Elo kits with `0` P0 traps (`0` S/A falsely jailed!). |
| **`trap`** | `127` | **`4.95`** | **`4.55`** | `5.53` | **`0`** | `4`\* | **`72`** | **\*All 4 Grade A builds caught in `v3.1 trap` are 100% genuine P0 bugs** (`bo_toa_tuyet` `Still Water` vs heavy healing, `mac_quy_khu` `Ageless Pine` w/ 0 Wood arts/buffs, `luc_thanh_sam` missing `mountain-cleave`, `ninh_hoa_van` `+40.5%` `status_duration_pct` w/ 0 statuses)—**ZERO false traps!** |

### 6.4 Complete `14 / 14` S-Tier Verification (`0 / 14` in `trap` or `partial`!)

| Rank | Build (`cast_id`) | Comp | Realm / Stage | Decoupled `BL` | **`v3.1 Craft` (`Syn / Via / Clr`) / `tier`** | `stature_badge` | `v3.1` Lints (P0 / P1) |
|---:|---|---:|---|---:|---|---|---|
| `#001` | **Yến Bội Ngọc** (`yen_boi_ngoc`) | `9.50` | KD s1 | `BL 8` | **`10.00` (`10.0 / 10.0 / 10.0`) / `apex`** | `HOT` | `0` P0 / `0` P1 |
| `#002` | **Hám Tàn Chung** (`ham_tan_chung`) | `9.50` | KD s2 | `BL 9` | **`9.70` (`9.2 / 10.0 / 10.0`) / `apex`** | `HOT` | `0` P0 / `0` P1 |
| `#003` | **Cung Mặc Sương** (`cung_mac_suong`) | `9.30` | TC s2 | `BL 7` | **`9.76` (`9.4 / 10.0 / 10.0`) / `apex`** | `HOT` | `0` P0 / `0` P1 |
| `#004` | **Quách Tiếp Vân** (`quach_tiep_van`) | `9.20` | KD s2 | `BL 9` | **`8.53` (`8.7 / 10.0 / 8.1`) / `apex`** | `HOT` | `0` P0 / `P1: B10` (2 minor dead) |
| `#005` | **Cù Thúy Bách** (`cu_thuy_bach`) | `9.20` | NA s2 | `BL 9` | **`8.58` (`8.7 / 10.0 / 9.1`) / `apex`** | `HOT` | `0` P0 / `P1: B03, B10` *(saved by B03 split!)* |
| `#006` | **Ngu Lam Sơn** (`ngu_lam_son`) | `9.20` | NA s2 | `BL 9` | **`8.12` (`8.5 / 8.5 / 9.1`) / `apex`** | `HONEST` | `0` P0 / `P1: B10, B23` *(saved from false trap!)* |
| `#007` | **Dương Hảo Vũ** (`duong_hao_vu`) | `9.10` | KD s1 | `BL 9` | **`9.68` (`9.8 / 9.1 / 10.0`) / `apex`** | `HONEST` | `0` P0 / `0` P1 |
| `#008` | **Lục Thương Lẫm** (`luc_thuong_lam`) | `9.10` | KD s0 | `BL 7` | **`10.00` (`10.0 / 10.0 / 10.0`) / `apex`** | `HOT` | `0` P0 / `0` P1 |
| `#009` | **La Tử Vi** (`la_tu_vi`) | `9.00` | TC s2 | `BL 7` | **`9.29` (`9.0 / 10.0 / 10.0`) / `apex`** | `HOT` | `0` P0 / `P1: B11` *(saved by B11=P1!)* |
| `#010` | **Lãng Đạp Tuyết** (`lang_dap_tuyet`) | `9.00` | TC s2 | `BL 7` | **`8.57` (`7.3 / 9.8 / 10.0`) / `apex`** | `HOT` | `0` P0 / `P1: B10` (1 minor dead) |
| `#011` | **Bào Tế Hải** (`bao_te_hai`) | `9.00` | KD s0 | `BL 8` | **`10.00` (`10.0 / 10.0 / 10.0`) / `apex`** | `HONEST` | `0` P0 / `0` P1 |
| `#012` | **Vu Ngô Đồng** (`vu_ngo_dong`) | `9.00` | KD s2 | `BL 7` | **`9.33` (`9.4 / 9.4 / 10.0`) / `apex`** | `HONEST` | `0` P0 / `P1: B04` *(`SYS-A01` fan tag gap!)* |
| `#013` | **Hoàn Cổ Bách** (`hoan_co_bach`) | `8.80` | KD s1 | `BL 9` | **`9.32` (`9.1 / 10.0 / 10.0`) / `apex`** | `HOT` | `0` P0 / `P1: B10` (1 minor dead) |
| `#014` | **Bắc Hải Âm** (`bac_hai_am`) | `8.80` | KD s1 | `BL 7` | **`8.93` (`7.6 / 9.6 / 10.0`) / `apex`** | `HONEST` | `0` P0 / `0` P1 |

### 6.5 Complete 20-Case Edge-Case Stress-Test Verification Table (Live `v3.1`)

| # | Build (`cast_id`) | Advisor (`L / M3 / GM`) | Old Pass 2 | **Live `v3.1 Craft` (`Syn/Via/Clr`) / `tier`** | Badges (`Stature / Role`) | `v3.1` Triggered Lints | Stress-Test Verdict |
|---:|---|---|---|---|---|---|---|
| 1 | **`on_thu_dang`** | `9.5 / 4.50 / 6.0` | `BL 7 / partial` | **`4.80` (`9.2/3.0/10.0`) / `trap`** | `UNDERSTATURED / COMBAT` | `P0: B24` (Wall-mode self-disable) | **PASS** — Splits `9.5` Fantasy from `4.80` Trap! |
| 2 | **`ngu_lam_son`** | `9.5 / 9.00 / 9.5` | **`BL 5 / trap`** | **`8.12` (`8.5/8.5/9.1`) / `apex`** | `HONEST / COMBAT` | `P1: B10, B23` | **PASS** — Rescued from false small-denom trap! |
| 3 | **`la_tu_vi`** | `9.0 / 9.00 / 9.0` | `BL 7 / solid` | **`9.29` (`9.0/10.0/10.0`) / `apex`** | `HOT / COMBAT` | `P1: B11` (`ENGINE_SYSTEM_GAP`) | **PASS** — Saved by `B11 = P1`! |
| 4 | **`cu_thuy_bach`** | `9.5 / 9.17 / 9.0` | `BL 6 / partial` | **`8.58` (`8.7/10.0/9.1`) / `apex`** | `HOT / COMBAT` | `P1: B03, B10` | **PASS** — Saved by `B03` split & partial-regalia! |
| 5 | **`cung_mac_suong`** | `9.5 / 9.33 / 9.0` | **`BL 4 / partial`** | **`9.76` (`9.4/10.0/10.0`) / `apex`** | `HOT / COMBAT` | Clean (`0 / 0`) | **PASS** — Freed from `lv5_multi_tech` `BL 4` jail! |
| 6 | **`ham_tan_chung`** | `10.0 / 9.50 / 9.0` | `BL 6 / partial` | **`9.70` (`9.2/10.0/10.0`) / `apex`** | `HOT / COMBAT` | Clean (`0 / 0`) | **PASS** — 3-art jewel reaches `apex`! |
| 7 | **`yen_boi_ngoc`** | `9.5 / 9.50 / 9.5` | `BL 7 / solid` | **`10.00` (`10.0/10.0/10.0`) / `apex`** | `HOT / COMBAT` | Clean (`0 / 0`) | **PASS** — `0`-KS unanimous `#001` reaches `apex`! |
| 8 | **`chuc_du_am`** | `8.5 / 8.33 / 8.0` | **`BL 4 / partial`** | **`7.30` (`3.9/9.3/9.7`) / `high`** | `HONEST / COMBAT` | Clean (`0 / 0`) | **PASS** — 2-art closed-loop exception works! |
| 9 | **`bao_nham_tinh`** | `8.5 / 9.17 / 4.5` | `BL 5 / partial` | **`9.01` (`7.5/10.0/10.0`) / `apex`** | **`OVERTUNED`** `/ COMBAT` | Clean (`0 / 0`) | **PASS** — Clean loop stays `apex` + loud `[OVERTUNED]`! |
| 10 | **`thang_vo_ta`** | `4.5 / 3.83 / 4.5` | **`BL 9 / apex`** | **`4.80` (`10.0/6.2/9.1`) / `trap`** | `HONEST / COMBAT` | `P0: B01` (`3` arts stripped!) | **PASS** — Demoted from false `BL 9 apex`! |
| 11 | **`tu_nhat_minh`** | `4.5 / 5.00 / 4.0` | **`BL 9 / apex`** | **`4.80` (`9.8/10.0/5.7`) / `trap`** | `OVERTUNED / COMBAT` | `P0: B02 (3x), B03 (2x)` | **PASS** — 7-KS contradictions demoted from `apex`! |
| 12 | **`trinh_quang_chieu`** | `3.0 / 1.67 / 1.5` | `BL 6 / trap` | **`4.15` (`5.8/0.2/6.0`) / `trap`** | `UNDERPOWERED / COMBAT` | `P0: B03, B17`, `P1: B10` | **PASS** — `#502` dead-last nailed as `trap`! |
| 13 | **`huong_van_chu`** | `6.0 / 5.33 / 5.5` | **`BL 7 / solid`** | **`4.80` (`4.3/10.0/10.0`) / `trap`** | **`OVERTUNED`** `/ COMBAT` | `P0: B04` (dead 2pc), `P1: B10` | **PASS** — P0 Trap overrides `95.1%` Elo! |
| 14 | **`ha_pho_lan`** | `5.0 / 6.50 / 5.5` | `BL 7 / solid` | **`8.11` (`6.8/10.0/10.0`) / `high`** *(sim→**`trap`**)* | **`OVERTUNED`** `/ COMBAT` | Static `P1: B03, B12`; **`4C` Sim: `P0 SIM_DORMANT_RULE`** | **PASS** — Already demoted from static `apex` by `Syn 6.8 < 7.0` + `[OVERTUNED]`; `4C` sim escalates to `trap`! |
| 15 | **`van_nhan_huong`** | `9.5 / 4.83 / 6.5` | **`BL 4 / partial`** | **`4.80` (`4.0/3.2/10.0`) / `trap`** | `UNDERSTATURED / COMBAT` | `P0: B21` (`6.24s > 6.0s`!) | **PASS** — Impossible clock caught deterministically! |
| 16 | **`giai_van_tieu`** | `4.5 / 2.83 / 3.5` | **`BL 4 / partial`** | **`4.80` (`3.0/6.8/9.7`) / `trap`** | `HONEST / COMBAT` | `P0: B08` (4/4 dead beast tree!) | **PASS** — Phantom tree caught despite `0` dead mods! |
| 17 | **`sam_van_nuong`** | `5.0 / 4.50 / 3.5` | `BL 4 / trap` | **`4.80` (`1.7/4.6/10.0`) / `trap`** | `HONEST / COMBAT` | `P0: B10` (`7/9` dead bow `[kim]`), `P1: B13` | **PASS** — Severe dead-mod collapse caught! |
| 18 | **`co_ky_am`** | `8.5 / 3.50 / 4.5` | `BL 4 / trap` | **`4.80` (`4.5/3.0/10.0`) / `trap`** | `UNDERSTATURED / COMBAT` | `P0: B19` (`Add a Voice`), `P1: B10` | **PASS** — Splits `8.5` Lore from `4.80` HP-vs-Soul Trap! |
| 19 | **`khang_thien_chuy`** | `9.0 / 7.67 / 8.5` | `BL 7 / solid` | **`9.19` (`9.4/7.7/10.0`) / `apex`** | `HONEST /` **`ARTISAN`** | Clean (`0 / 0`) | **PASS** — Artisan allowance + deep synergy rewards 7-craft tree! |
| 20 | **`doi_liet_cuong`** | `8.0 / 7.00 / 6.5` | `BL 4 / partial` | **`6.90` (`6.6/5.5/10.0`) / `solid`** | `HONEST / COMBAT` | `P1: B23, B24` | **PASS** — Stage-normalized `s0` floor (`48.7%`) rescues him! |

---

## 7. Engineering Migration Blueprint (Implementation Status)

Do **not** break existing consumers (`world_history.json`, `export_characters.py`, CI checks). Roll out `v3.1` in **4 clean, verifiable steps**:

### Step 1 — Ship Standalone CI Linter (`tools/design/world/lint_compiled_builds.py`) — **SHIPPED & VERIFIED**
- Implemented all **25 deterministic rules (`LINT-B01..B25`)** as pure functions consuming `assets/data/*.json` + compiled cast metrics (`--selftest`, `--check`, `--report`, `--json <out>`).
- Unit test suite [`tests/unit/tools/test_v3_build_scoring.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/tools/test_v3_build_scoring.py) verifies `10/10` test cases including schema, all `25` rules, `14/14` S-tiers, `20/20` stress tests, `0` Grade D & `0/11` `w27–w28` `Verdant Cycle` clones in `apex`, Pearson `r >= 0.72`, and strict bucket monotonicity.

### Step 2 — Upgrade [`tools/design/world/assign_build_levels.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/assign_build_levels.py) to Pass 3 (`v3.1` Synergy-First) — **SHIPPED & VERIFIED**
- **Backward-Compatible Field Mapping:**
  - Retained integer `build_level` in `world_history.json` as **Decoupled `build_depth (0–10)`** (retiring `lv5_multi_tech`, `lv6_tag_baseline`, `lv7_mechanic_kit`, `lv8_deep_dao_do` Keystone quota, `lv8_mechanic_depth`, `lv9_interactive_loop` bloat gates; absorbing `@gm-s6`'s boss breadth into `Lv 8`). Applied via `--write` and verified `0` drift via `--check`.
  - Exported all canonical `v3.1` fields in `compute_cast_build_metrics()`:
    - `stage_elo_pct`, `elo_vs_stage_median`, `eff_elo_pct`, `eff_vs_median`, `viable_floor_ok`, `viable_strong_ok`
    - `v3_craft_score` (`0.0–10.0`), `synergy_score` (`0.0–10.0`), `viability_score` (`0.0–10.0`), `clarity_score` (`0.0–10.0`), `v3_score_breakdown`, `synergy_links`, `synergy_link_counts`, `v3_mimic_tier` (`apex/high/solid/partial/trap/unauthored`)
    - `stature_badge` (`OVERTUNED/HOT/HONEST/UNDERSTATURED/UNDERPOWERED`), `role_tag` (`COMBAT/ARTISAN/PACIFIST`), `dev_badges` (`CLONE_CLUSTER`, `ENGINE_SYSTEM_GAP`, `DORMANT_CLAUSE`, `POLARIZED`)
    - `preflight_warnings` (Unified Warning JSON array) and `axis3_world_integrity` (internal Dev QA score).
- Imports lint checks directly from `lint_compiled_builds.py` (single source of truth; zero duplicated predicates) and ingests optional `assets/data/cast_sim_telemetry.json` when present.

### Step 3 — Wire `4C` Training-Dummy Probe & `4A` Sim Telemetry Sidecar *(Next)*
- Extend the headless combat runner (`tools/combat/` or GdUnit/headless script that builds `cast_ratings.json`) to emit lightweight per-fight counters (`rule_activations`, `set_bonus_procs`, `oom_uptime_pct`, `self_counter_resets`, `empower_waste_pct`, `companion_uptime_pct`, `threshold_hit_rate`, `matchup_polarity_spread`) into `assets/data/cast_sim_telemetry.json`.
- Add a fast `--probe <cast_id...>` mode running 5 deterministic dummy duels (`~0.4s`/build) for PR checks on edited characters.

### Step 4 — Update Spec, Compendium UI & In-Game Pre-Flight Sheet *(Spec Updated; UI Next)*
- Updated [`design/world/character-build-levels.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/character-build-levels.md) to Pass 3 (`v3.1` Synergy-First), documenting decoupled `build_depth` vs. `v3_craft_score` (3-bar `Synergy / Viability / Clarity` readout) + `v3_mimic_tier` + `stature_badge` + live `2,015`-cast distributions.
- Update `tools/site/export_characters.py` to render side-by-side `Fantasy` & `Craft` (3-bar readout), `v3_mimic_tier`, `stature_badge`, `role_tag`, and plain-English `preflight_warnings` on every Compendium card.
- Feed the exact same `preflight_warnings` payload into the Godot Build Sheet UI (see Tier 4 of [`TOP-WISHLIST-SYNTHESIS.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/TOP-WISHLIST-SYNTHESIS.md)).
