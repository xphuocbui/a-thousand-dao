# Act XI: Heavenly Tribulation (Thiên Kiếp) — Combat Balance & Mechanics Critic Rubric

- **Owner:** `@tk-critic-builds` (Combat Balance & Tribulation Mechanics Critic)
- **Scope:** Wave 2 staging packs (`pack_step1_na_bosses.json`, `pack_step2_ht_bosses.json`), `tribulation_rules.json` step configs, `tribulation_bosses.json` merged pool, tempered buffs, rewards, and Wave 3 live harness / cast verification.
- **Authoritative Sources:**
  - `design/gdd/thien-kiep.md` (Core Rules 1–13, Formulas A–E, `AC-TK-67..79`, OQ #2/#3/#6/#7/#9)
  - `src/gameplay/tribulation/tribulation_rules.gd`, `tribulation_runner.gd`, `tribulation_harness.gd`
  - `src/gameplay/session/game_session.gd` (`_create_tribulation_reward_item`, `_run_tribulation`, `claim_tribulation_reward`) & `src/gameplay/character/stat_sheet.gd` (`_add_tribulation_mods`)
  - `production/qa/evidence/tech-setup/a4-calibration-2026-11-30.md` (Locked Ruling A4 Option B: `U[4] = 1758.33`, `BLOCK_UNIT[4] = 48.181`)
  - Standing rulings: `balance-depth.md`, `builds-are-the-game.md`, `difficulty-targets.md`, `no-environment-conditions.md`, `no-spatial-fight.md`.

---

## 0. Severity Levels & Review Philosophy

Aligned with `balance-depth.md` and `builds-are-the-game.md`:

- **P0 — HARD FAIL (Blocking):** Any schema/lint error (`AC-TK-68..79`), uncompilable build, forbidden key (`equiv_realm`), escape art, duplicate reward within a step, unmaterializable reward, cloned boss kit, missing threat kind, broken macro harness target (`AC-TK-67`), fatigue-stall brick wall, or environment/spatial rule violation. **Must be fixed to zero P0s before merge/sign-off.**
- **P1 — REVISION REQUIRED (Blocking before Wave 3 freeze):** Materially uneven intra-step reward value trap (one boss drops a "never pick" dud vs. an auto-pick), lopsided threat-kind death share (`> 75%` from one kind on baseline), weak archetype differentiation (`>= 2` shared arts without distinct effects/resists/archetype), or uncorroborated `off_estimate`/`ehp_estimate` paper fudge. **Must be resolved or explicitly waived with justification.**
- **P2 — ADVISORY / INFO (Non-Blocking):** Slightly strong/OP specialized player builds (`cu_thuy_bach`, maxed-tree field/mutation builds) surviving at `95–100%`, minor flavor tweaks, or optional tuning suggestions. Per `balance-depth.md`, **never** open extra rebalance loops over strong player-build outliers when the macro targets hold.

> **Core Tuning Law (`thien-kiep.md` Formulas C):** *One knob cannot tune both targets.* Boss pools (`n_body`, `n_qi`, `boss_pool_mult`, `pool_ramp`) and raw offense (`layers`, `M`) govern **`base_mean`**; threat-kind coverage, elemental/soul damage profiles, resists, and build-countering mechanics govern **`edge_mean`** and **`edge_min`**. If `edge_mean` is too high, do **not** bloat boss HP into a fatigue wall — sharpen counterplay checks across `body`, `qi`, and `soul`.

---

## 1. Gate 1 — Mechanical Identity & Anti-Clone Gate

Every boss must embody a real PoE/RMJI-style combat build (`builds-are-the-game.md`), not a bare stat stick with swapped names.

| ID | Criterion | Hard PASS Requirement | FAIL Trigger | Severity |
|---|---|---|---|---|
| **G1.1** | **Pool Size & Finality** | Step 1 (`ket_dan_to_nguyen_anh`): **6** bosses (`2 body / 2 qi / 2 soul`). Step 2 (`nguyen_anh_to_hoa_than`): **9** bosses (`3 body / 3 qi / 3 soul`). Every shipped boss has `"provisional": false`. | Wrong count, imbalanced kind split, or `"provisional": true` left on any boss. | **P0** |
| **G1.2** | **Anti-Clone Art Loadout** | No two bosses in the **same step** share `>= 2` identical library arts **unless** they have genuinely distinct `effects`, distinct primary `resist` profiles, and distinct combat archetypes (e.g., burst-bleed vs. slow-ward-tank). **Zero** identical art sets anywhere across all 15 bosses. Ideal target: `<= 1` shared art per intra-step pair. | Any pair in a step shares all arts, or shares `>= 2` arts with near-identical stats/resists/effects (reskinned clone). | **P0** (identical) / **P1** (`>= 2` shared without distinct kit) |
| **G1.3** | **Archetype Richness** | Boss builds use the real `FighterCompiler.from_build_file()` toolkit (`arts`, `layers`, `n_body`, `n_qi`, `ward`, `body_shield`, `purity`, `resist`, `divine_sense`, `soul_res`, `crit`/`evade`/`acc`, and `effects` where fitting). Across each step, bosses span distinct mechanical hooks (e.g., high-block/body-shield bruiser, bleed/sunder executioner, elemental DoT/burn/poison/chill-slow, burst lightning caster, ward-drain/qi-pressure, Heart-Demon/soul-pierce/curse controller). | Generic 3-art stat blocks where all `body` (or `qi`, or `soul`) bosses play identically. | **P1** |
| **G1.4** | **Truthful `main_kind` Identity** | Declared `main_kind` (`body` / `qi` / `soul`) must match the boss's actual compiled offense: `body` bosses lead with physical/bleed/sunder/heavy-hit arts & phys/body scaling; `qi` bosses lead with elemental (`lightning`/`fire`/`cold`/`wood`/etc.) arts, high `purity` & elemental debuffs/wards; `soul` bosses lead with `soul_part` / `divine_sense` / Heart-Demon (`tam_ma`) / curse pressure (while respecting `soul_share <= 0.50`). | `main_kind` disagrees with actual art `dtype`/`soul_part` composition (e.g., a `"soul"` boss with zero soul arts, or a `"body"` boss dealing mostly elemental damage). | **P0** |
| **G1.5** | **Real Counterplay & Readability** | Every boss's threat is readable on the pre-attempt pool card (`TribulationScreen`) and has real player build/prep counterplay: Lightning/elemental resist, Block/Body-Shield/Phys resist, `soul_res` / Đạo Tâm / Heart-Demon control (OQ #6), Cleanse / Status resist, Sustain/Qi regen, Ward-break / Burst, or Foreseen prep (pills, talismans, formation diagrams). | Uncounterable gimmick (e.g., unavoidable one-shot bypass with no defensive stat answer, or infinite heal/ward loop under `no_heal`). | **P0** |
| **G1.6** | **No Retired Environment or Spatial Rules** | Zero terrain/place/vein/biome/weather conditions (`no-environment-conditions.md`, Combat Rule 26; request tags strictly `["tribulation"]`) and zero spatial/position/distance mechanics (`no-spatial-fight.md`). | Any art/effect referencing `vein`, biome, weather, terrain, range, or position. | **P0** |

---

## 2. Gate 2 — Lint & Schema Gate (`AC-TK-68..79`)

Every step in `tribulation_rules.json` and every boss in `tribulation_bosses.json` (and Wave 2 packs) must pass `TribulationRules.lint(gd)` with **`0` errors**, plus the per-step truthfulness checks below.

| ID | AC Ref | Criterion | Hard PASS Requirement | FAIL Trigger | Severity |
|---|---|---|---|---|---|
| **G2.1** | `AC-TK-74` | **Zero `equiv_realm`** | No boss record contains an `equiv_realm` key with *any* value (`null`, `0`, `3`, `4`, etc.). Suppression always uses the step's `to_realm` (`3` for Step 1, `4` for Step 2). | `equiv_realm` key present on any boss. | **P0** |
| **G2.2** | `AC-TK-68`, `AC-TK-69`, `AC-TK-75` | **Weights, Multipliers & Ramp** | `weight > 0.0`; `1.0 <= boss_pool_mult <= bm_max`; `1.0 <= bm_max <= pool_ramp`; per-step `wave_count >= 1`; `bm_max * pool_ramp^(wave_count - 1) <= m_cap (10.0)`. | Any bound violated. | **P0** |
| **G2.3** | `AC-TK-73` | **Valid Combat Arts & Zero Escape** | `2 <= arts.size() <= 5`; every `{"lib": id}` exists in `assets/data/combat_library.json` (and any inline art passes Combat art lint); **zero escape arts** (`escape == 0.0` both in source and post-compile); every art `cooldown >= cooldown_min (0.5 s)`; every `resist` key in `CombatConstants.DTYPES`; every `build.effects` entry exists in `combat_effects.json`; `TribulationRunner.compile_boss()` returns non-null with **`0` compiler errors**. | `< 2` or `> 5` arts, unknown library art/effect/dtype, any escape art, `cd < 0.5`, or any `FighterCompiler` error. | **P0** |
| **G2.4** | `AC-TK-72` | **Soul Offense Cap** | `off_shares.soul <= soul_share_max (0.50)` on every boss, AND actual compiled art kit cannot exceed `~50%` soul damage share (e.g., soul bosses pair soul arts with lightning/phys/qi arts so `soul_share` stays truthful `<= 0.50`). | `soul_share > 0.50` or deceptive `off_shares` masking a pure-soul kit. | **P0** |
| **G2.5** | `AC-TK-76`, `AC-TK-77` | **Coverage & Weight Balance** | `off_shares` keys `{body, qi, soul}` all `>= 0` and sum to `1.00 ± 0.01`; `main_kind` is strictly the largest share in `off_shares`; step pool `>= wave_count`; all 3 kinds present; for pool `>= pool_target (6)`, every `main_kind` weight share `<= kind_share_max (0.50)`. **Act XI Target:** exact **`33.3%` (`1/3`)** weight share per kind (`body` = `qi` = `soul`). | Missing kind, `main_kind` not largest share, or kind weight share `> 0.50` (**P0**); kind weight share `> 0.40` without explicit rationale (**P1**). | **P0** / **P1** |
| **G2.6** | `AC-TK-70`, `AC-TK-71` | **Per-Step Truthful `r_b` & `kill_t`** | Evaluated against each step's **own truthful `baseline_ref`** (R2 `ket_dan` baseline for Step 1; R3 `nguyen_anh` baseline `{off: 1500.0, ehp: 9400.0}` for Step 2 — engine must read per-step `baseline_ref` with top-level fallback!):<br>• `r_b = (off_estimate * ehp_estimate) / (baseline_ref.off * baseline_ref.ehp) ∈ [band_min, band_max]` (`[0.10, 0.35]`)<br>• `kill_t = (ehp_estimate * m_eff_last) / baseline_ref.off <= stall_time (60.0 s)`<br>• **Anti-fudge check:** `off_estimate` and `ehp_estimate` must monotonically align with the compiled boss's real wave-1 combat strength (a heavier/tankier build must have higher `ehp_estimate`, and no boss may systematically stall baseline fights past `60.0 s` into fatigue). | Any boss outside `[0.10, 0.35]` or `kill_t > 60.0 s`, or Step 1 evaluated against R3's `baseline_ref` (**P0**); blatantly fudged paper estimates contradicting compiled combat metrics (**P1**). | **P0** / **P1** |
| **G2.7** | `AC-TK-79` | **Tempered Buff W Budget & Stacking** | Every mod key exists in `stat_power_weights` with positive weight; every `value >= 0`; total W `<= step.tempered_buff_w` (fallback top-level `60.0 W`):<br>• Step 1 (`ket_dan_to_nguyen_anh`): budget **`<= 40.0 W`** (recommended `36–40 W`, strictly lower than Step 2's `60.0 W`).<br>• Step 2 (`nguyen_anh_to_hoa_than`): budget **`<= 60.0 W`** (`<= 4.11%` of live `~1,460 W` Đạo Đồ v5 DT tree).<br>• Distinct `step_id` (and clean distinct `source` label, e.g., `tribulation_tempered_na` / `tribulation_tempered`) verified to **stack additively** in `StatSheet._add_tribulation_mods()` when a player clears both Step 1 and Step 2, and persist cleanly across save/load (`AC-TK-49`). | Over W budget, unknown/negative stat key, or Step 2 overwriting Step 1's buff on `player.tribulation_buffs` / `StatSheet`. | **P0** |
| **G2.8** | `AC-TK-78` | **Reward Lint & Runtime Materialization** | Every boss's `reward` passes `_lint_boss_reward()` (`kind` in `items_rarity.kind_offset`, `rarity ∈ 1..6`, `qty >= 1`, `_template_exists() == true`) **AND** `GameSession._create_tribulation_reward_item(choice)` returns a non-empty valid item dict matching the intended item (no empty dict, no silent random fallback — specifically guard against `cong_phap` `techniques` vs `templates` mismatch, unique `named_artifact` collisions, omitted `age` on `herb` defaulting to `10.0`, omitted `quality` on `pill` defaulting to `1`, and missing `tier` on `talisman`). | Lint failure, empty dict on claim, or silent fallback to wrong item/tier. | **P0** |

---

## 3. Gate 3 — Live Harness Target Gate (`AC-TK-67`) & Cast Spot-Check

Paper estimates (`r_b`, `kill_t`) are **never** sufficient to pass Gate 3. Both steps MUST be executed through real headless `TribulationHarness.measure()` using compiled `CombatService` fights against compiled reference fighters (`assets/data/combat_reference_fighters.json`) AND spot-checked against real live cast/NPC builds.

### 3.1 Step 2: `nguyen_anh_to_hoa_than` (*Hóa Thần Đại Thiên Kiếp*, 3 Waves, `dest_realm = 4`)

- **Engine Constants:** `U[4] = 1758.33`, `BLOCK_UNIT[4] = 48.181` (Locked Ruling A4 Option B).
- **Reference Fighters:** Baseline = `typical-r3`; Edge = `[top_end-r3, top_end_the_tu-r3]`.
- **Sample Size:** **`N >= 2,000`** deterministic seeded runs per reference build (`N = 2,000` minimum; `N = 4,000` welcome for final Wave 3 sign-off).

| ID | Metric | Hard PASS Band | FAIL Trigger | Severity |
|---|---|---|---|---|
| **G3.1** | `edge_mean` | **`[0.87, 0.93]`** (`0.90 ± 0.03`) | `< 0.87` or `> 0.93` | **P0** |
| **G3.2** | `edge_min` | **`>= 0.80`** (every edge reference build individually `>= 0.80`) | Any edge build `< 0.80` | **P0** |
| **G3.3** | `base_mean` | **`[0.45, 0.55]`** (`0.50 ± 0.05`) | `< 0.45` or `> 0.55` | **P0** |
| **G3.4** | **Tri-Kind Failure Coverage** | Aggregate failures across reference runs span **all 3 threat kinds** (`body > 0`, `qi > 0`, `soul > 0`). On baseline (`typical-r3`), no single threat kind accounts for `> 75%` of all failures (ideal: all 3 kinds `>= 10%` of baseline failures). | Any threat kind has `0` failures across all reference runs (**P0**); one kind accounts for `> 80%` of baseline deaths (**P1**). | **P0** / **P1** |
| **G3.5** | **Wave Pacing & Zero Stall** | `by_ending["time"] == 0` (no 300 s hard timeout). Draw/fatigue endings (`by_ending["draw"]`) do not dominate (`<= 10%` of failures). Edge wave-1 death rate `<= 5%` of edge runs (waves 2–3 carry the attrition climax). | Timeout/fatigue brick-wall boss, or edge builds getting RNG-executed on Wave 1 `> 5%` of runs. | **P0** (timeout/wall) / **P1** (wave-1 spike) |
| **G3.6** | **Realms `roll_target` Alignment** | `TribulationRules.roll_target(edge_mean)` lies in `[0.215, 0.230]` (consistent with `0.20 / max(p_t_ref, 0.20)` and Realms OQ #2 / OQ #8). | Outside `[0.215, 0.230]`. | **P0** |

### 3.2 Step 1: `ket_dan_to_nguyen_anh` (*Nguyên Anh Tiểu Thiên Kiếp*, 2 Waves, `dest_realm = 3`)

- **Engine Constants:** `U[3] = 100.0`, `BLOCK_UNIT[3] = 2.254`.
- **Reference Fighters:** Baseline = `typical-r2`; Edge = `[top_end-r2, top_end_the_tu-r2]`.
- **Sample Size:** **`N >= 2,000`** deterministic seeded runs per reference build.

| ID | Metric | Hard PASS Band | FAIL Trigger | Severity |
|---|---|---|---|---|
| **G3.7** | `edge_mean` | **`[0.90, 0.96]`** (`0.93 ± 0.03`) | `< 0.90` or `> 0.96` | **P0** |
| **G3.8** | `edge_min` | **`>= 0.85`** (every edge reference build individually `>= 0.85`) | Any edge build `< 0.85` | **P0** |
| **G3.9** | `base_mean` | **`[0.55, 0.65]`** (`0.60 ± 0.05`) | `< 0.55` or `> 0.65` | **P0** |
| **G3.10** | **Fair Progression & Anti-Brick-Wall** | • No single boss causes `> 60%` of Step 1 failures on baseline.<br>• Edge wave-1 death rate `<= 3%` of edge runs (no sudden unfair wave-1 brick-wall boss).<br>• Zero timeout/fatigue walls (`by_ending["time"] == 0`, draw `<= 10%` of failures).<br>• Threat diversity: at least `2` threat kinds cause failures on baseline (target: **all 3** `body`, `qi`, `soul` `> 0`). | Any single brick-wall boss causing `> 60%` of deaths or `> 3%` edge wave-1 wipes, or timeout/fatigue wall. | **P0** (wall/timeout) / **P1** (single-kind dominance) |
| **G3.11** | **Macro Progression Sanity (`difficulty-targets.md`)** | Document combined R2->R3 breakthrough feel (`pill_roll × p_t_edge`) so adding the 2-wave tribulation honors the player's edge (`~0.30` gate target in `difficulty-targets.md`) without creating a punishing death trap for well-built Kết Đan cultivators. | Unexplained severe regression to R2->R3 progression. | **P1** |

### 3.3 Live Cast / NPC Build Spot-Check (Both Steps)

Run `TribulationHarness.measure()` (`N >= 200` per sampled live character) on real compiled world-cast fighters from seed `101`:
- **Step 1 (`ket_dan_to_nguyen_anh`):** Sample at least **4–6 live R2 Kết Đan cast builds** spanning distinct archetypes (e.g., upper-quartile `kiem_tu`, `phap_tu`, `the_tu`, plus a median-Elo R2 cultivator).
- **Step 2 (`nguyen_anh_to_hoa_than`):** Sample at least **4–6 live R3 Nguyên Anh cast builds** spanning top-end and median tiers (e.g., `cu_thuy_bach` [#1 `the_tu`], `nhiep_co_tan` [#2 `the_tu`], `le_tieu_hon` [#3 `phap_tu`], plus `1–3` median-Elo R3 cast around `~59.9k` Elo).

| ID | Criterion | PASS Rule | FAIL Trigger | Severity |
|---|---|---|---|---|
| **G3.12** | **Zero Runtime / Compiler Failures** | All sampled live cast characters compile and complete `TribulationHarness.measure()` with `0` errors/crashes. | Any crash or combat error. | **P0** |
| **G3.13** | **Gradient Sanity (Top > Median)** | Top-quartile live cast builds survive substantially more often than median-Elo live cast builds; top-tier builds are **not** brick-walled (`>= 60%` survival on top-3 R3 cast and upper-quartile R2 cast); median cast builds face real risk (not `100%` trivial cakewalk across all sampled median builds). | Top-tier R2/R3 cast brick-walled (`< 50%` survival), OR every median cast survives `100%` effortlessly. | **P0** (brick-wall / trivialized) / **P1** (flat gradient) |
| **G3.14** | **OP Outlier Tolerance (`balance-depth.md`)** | Elite outliers (e.g., `cu_thuy_bach` at `84.7k` Elo surviving at `95–100%`) are **ACCEPTED (INFO)** and must **not** trigger boss-HP inflation. | N/A — explicitly protected against over-nerfing. | **P2 (Info)** |

---

## 4. Gate 4 — Reward Economy & Player Fun Gate

Surviving a Heavenly Tribulation is the peak payoff of a cultivator's life (`thien-kiep.md` Game Feel & Rule 9). Every reward choice must feel earned, distinct, exciting, and exploit-free.

| ID | Criterion | Hard PASS Requirement | FAIL Trigger | Severity |
|---|---|---|---|---|
| **G4.1** | **Zero Duplicate Rewards Within a Step** | All **6** bosses in Step 1 have **6 distinct `(kind, template)` pairs**. All **9** bosses in Step 2 have **9 distinct `(kind, template)` pairs**. (Changing only `qty` of the same template still counts as a duplicate and **FAILS**!) Every 2-wave Step 1 clear guarantees 2 distinct choices; every 3-wave Step 2 clear guarantees 3 distinct choices. | Any two bosses in the same step share `(kind, template)`. | **P0** |
| **G4.2** | **Rarity Formula Truthfulness** | Each reward's `rarity` field accurately matches `items_rarity.json` (`rarity = clamp(kind_rank + kind_offset[kind], 1, 6)`):<br>• `treasure`: template `rarity` (`offset 0`)<br>• `material`: template `rarity + 1` (`offset 1`, capped at `6`)<br>• `pill`: `pill_band_edges` band + `1` (`offset 1`)<br>• `talisman`: `material_rarity + 1` (`offset 1`)<br>• `artifact`: `grade + 1` (`offset 1`)<br>• `herb`: template `rarity` (`offset 0`)<br>• `cong_phap`: `tier + 2` (`offset 2`). | Authored `rarity` disagrees with `items_rarity.json` bounds or out of `1..6`. | **P0** |
| **G4.3** | **Tier-Appropriate Rarity & Value Bands** | • **Step 1 (`ket_dan_to_nguyen_anh`):** Rarity **`3–5`** (core `R4`, selective `R5`; **zero `R6`** endgame treasures!). Estimated total drop value **`~400 – 4,500`** spirit stones equivalent.<br>• **Step 2 (`nguyen_anh_to_hoa_than`):** Rarity **`4–6`** (core `R5–R6`; **zero `R1–R3`** junk!). Estimated total drop value **`~1,500 – 28,000`** spirit stones equivalent (or equivalent build-defining rarity/utility).<br>• **No Intra-Step Dud Trap:** Within a step, every reward must be competitively appealing for at least one major build/progression goal (no 150-stone ore competing next to a 24,000-stone R6 lotus!). | R6 treasure dropped in Step 1, R1–R3 junk dropped in Step 2 (**P0**); extreme intra-step value/appeal cliff creating an obvious dud (**P1**). | **P0** / **P1** |
| **G4.4** | **Act X Integration & Category Spread** | Each step spans **`>= 3` distinct reward kinds** (e.g., `treasure`, `pill`, `material`, `talisman`, `artifact`) — never homogeneous material dumps. Actively integrates newly authored **Act X treasures & pills** (e.g., Step 1: `ngu_sac_linh_lo`, `thien_cong_dao_tinh`, `dao_an`, `dao_slip`, Act X R3–R4 pills/materials/talismans; Step 2: `thien_loi_dao_tuy`, `han_bang_linh_phach`, `ngo_dao_co_tra`, `tay_tran_linh_tuyen`, `cuu_chuyen_dinh_hon_chau`, `dia_mach_linh_tam`, `thai_at_tinh_can_lien`, `bat_tu_thanh_moc_tam`, `thai_hu_khong_tinh`, `pha_canh`, R5–R6 materials/pills). Thematic link between boss archetype and reward. | `< 3` reward kinds in a step, zero Act X integration, or jarring thematic mismatch. | **P1** |
| **G4.5** | **Zero Economy Exploits** | • Every `treasure` with `max_uses: 1` (or any `treasure`) has **`qty: 1`** (never `qty > 1` enabling free duplicate vendor liquidation).<br>• Stackable consumables/materials have bounded `qty` (`material`: `2–6`, `pill`: `1–3`, `talisman`: `1–3`, `artifact`: `1`).<br>• **Zero unique `named_item` collision traps:** Do not assign a world-unique `named_artifact` that may already be owned by an NPC if `_create_tribulation_reward_item` would fail or duplicate a unique artifact! | `qty > 1` on a `max_uses: 1` treasure, absurd stack windfall, or unique named-item collision risk. | **P0** |

---

## 5. Wave 2 & Wave 3 Review Scorecard Template

When reviewing `pack_step1_na_bosses.json`, `pack_step2_ht_bosses.json` (Wave 2), and the merged live assets + harness run (Wave 3), `@tk-critic-builds` will post a structured verdict using this checklist:

```markdown
### Tribulation Critic Verdict — [Step / Pack Name] — [PASS | FAIL]
- **Gate 1 (Identity & Anti-Clone):** [PASS/FAIL] — Pool count, shared-art matrix max overlap, archetype & counterplay audit, zero env/spatial tags.
- **Gate 2 (Lint & Schema AC-TK-68..79):** [PASS/FAIL] — `TribulationRules.lint()` error count, `equiv_realm`, arts/escape, `soul_share`, `kind_share`, per-step `r_b` & `kill_t`, `tempered_buff` W & stacking, reward materialization.
- **Gate 3 (Live Harness AC-TK-67 & Cast Spot-Check):** [PASS/FAIL] — `N`, `edge_mean`, `edge_min`, `base_mean`, `by_boss_kind`, `by_wave`, `by_ending`, `roll_target`, live cast R2/R3 spot-check table.
- **Gate 4 (Reward Economy & Fun):** [PASS/FAIL] — Uniqueness (`6/6` or `9/9`), rarity truthfulness, tier/value spread, Act X integration, exploit audit.
- **P0 Blockers (must fix):** [list with exact boss_id / field / observed vs required]
- **P1 Revisions (fix before freeze):** [list]
- **P2 Advisory (non-blocking):** [list]
```

---

## 6. Cross-Agent Notes & Early Watch-Items

1. **For `@tk-engine`:** Note two live-code items discovered during rubric audit:
   - `TribulationRules.lint()` (`src/gameplay/tribulation/tribulation_rules.gd:282-286, 335, 374`) and `TribulationHarness.evaluate_targets()` (`src/gameplay/tribulation/tribulation_harness.gd:81-86`) currently read only top-level `baseline_ref`, `pool_ramp`, `tempered_buff_w`, and `targets`. Adding optional per-step overrides (falling back to top-level keys) is essential so Gate 2 (`G2.6`, `G2.7`) and Gate 3 (`G3.1–G3.10`) work truthfully for both steps without breaking existing unit tests.
   - `GameSession._create_tribulation_reward_item()` (`src/gameplay/session/game_session.gd:8765`) looks up `items_cong_phap.templates`, whereas `TribulationRules._template_exists()` (`tribulation_rules.gd:533`) checks `items_cong_phap.techniques`. Verify/align if any `cong_phap` reward is ever used, and check `items.talisman(tpl, qty)` tier handling for high-tier talisman rewards (`pha_canh`, etc.).
2. **For `@tk-build-smith`:** Remember A4 Option B (`U[4] = 1758.33`, `BLOCK_UNIT[4] = 48.181`) means Step 2 (`dest_realm = 4`) boss builds scale by `~1/7` in `layers`/`n_body`/`n_qi`/`block` relative to Step 1 (`dest_realm = 3`, `U[3] = 100.0`, `BLOCK_UNIT[3] = 2.254`). Never copy raw Step 1 numbers into Step 2 (or vice versa)!
3. **For `@tk-lore-advisor`:** Check `max_uses` on every Act X treasure (`qty: 1` mandatory!) and verify `rarity` values against `items_rarity.json` (`kind_offset`) so every reward clears `G4.1–G4.5` on the first pass.
