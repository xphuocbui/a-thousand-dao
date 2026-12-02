# Post-M1/M2/M3 Comprehensive Macro Balance & Solvency Check

> **Date**: 2026-12-02
> **Repository / Branch**: `C:\Users\xphuo\IdeaProjects\my-game` (`main` @ `4e5243c25`)
> **Engine**: Godot `4.7.1.stable.official.a13da4feb` (`C:/Godot/Godot_v4.7.1-stable_win64_console.exe`) with Tier 2A/2B/2C native `world_core` & C++17 `fight_core`
> **Prior Baseline**: [`production/qa/evidence/balance/m1-macro-sink-calibration.md`](m1-macro-sink-calibration.md) (2026-12-01)
> **Governing Docs**: `design/gdd/regional-economy-trade.md`, `design/gdd/market.md`, `design/gdd/canh-gioi.md`, `design/gdd/living-world-tick.md`, `design/gdd/progression-edges.md`, `design/gdd/dao.md`, `design/gdd/spirit-beasts.md`
> **Data Sources Analyzed (`FOUND`)**: `assets/data/economy.json`, `assets/data/dao.json`, `assets/data/character_edges.json`, `assets/data/cast_ratings.json`, `assets/data/combat_rankings.json`, `assets/data/cultivation_realms.json`, `assets/data/world_generation.json`, `assets/data/world_history.json`, `assets/data/crafting_refining.json`, `assets/data/crafting_talismans.json`, `assets/data/creatures_linh_thu.json`, `assets/data/creatures_linh_trung.json`, `assets/data/items_artifacts.json`, `assets/data/items_recipes.json`, `assets/data/items_herbs.json` (`progression_edges.json` and `market.json` do not exist as separate files; their data live in `character_edges.json` and `economy.json`)

---

## 1. Executive Verdict & Scorecard

### Overall Verdict: **`NEEDS TUNING`** *(Zero `P0` exploits or conservation breaks; four concrete `P1` tuning/distribution gaps across `_HOUSE_CATS`, realm census/stage pacing, high-tier price ceilings, and cast-NPC Way assignment)*

The post-M1/M2/M3 macro economy is **structurally sound and solvent**: `MoneyLedger` conservation holds to `< 5e-7`, annual money growth converges smoothly inside `[-2%, +5%]` with `0/160` `AC-RE-37` violations, every Great Sect remains `thriving` with `0` insolvencies or hoard breaches, commons pools stay `>= 2.42` seasons above mission demand, Tier-1 consumables remain affordable, and all `12` flagship Ways in `dao.json` pass every Formulas D1/D2 budget and cap lint with `0` outliers.

However, empirical 200-season simulations expose **four `P1` balance imbalances** ready for targeted tuning:
1. **`_HOUSE_CATS` uniform 1/8 weighting** (`market_auctions.gd:40-49, 3062`) still holds aggregate T2–T3 fair-reserve Great-Seat `>=2` clearing at **`37.6%–40.5%`** (vs `>= 50%` target), even though core 5 categories clear **`64.4%`**.
2. **Realm census & Stage-3 monoculture drift** (`world_generation.json:613` `npc_cultivation_seasons_per_stage = 14` × post-M1 high-realm `econ_mult` `1.20–1.61×`): within 50 years, `R1/R2/R3/R4` swell **`+31%` to `+167%`** above `canh-gioi.md` C2 targets while `96%–100%` of `R1–R4` NPCs stack at Đại viên mãn (Stage 3), even though `npc_step_chance` (`p_step`) itself is on target.
3. **Permanent high-tier price ceiling lock** (`ceiling_streak_max = 197/200` seasons across all 4 seeds): `pill5` (`2.50`), `special1` (`2.48–2.59`), `pill4` (`2.25`), and `artifact6` (`1.92–2.20`) pin at/above `p_max`, lifting demand-weighted world means for `special`, `pill`, `artifact`, `talisman`, and `ore` above the `0.90–1.15` band.
4. **Zero Day-1 Ways on authored cast `R2–R4` NPCs** (`build_generator.gd:653` `created_by != "cast"`): `0/202` living authored `R2/R3/R4` cast members (`0/27` Nguyên Anh, `0/2` Hóa Thần) hold a Way at Year 0, while newly broken-through NPCs rapidly acquire Ways by Year 10 (`28` R2 / `7` R3 / `3` R4).

| Domain | Verdict | Key Empirical Result (Post-M3 `main`) | Target / Gate |
|---|---|---|---|
| **Economy & Solvency (`AC-RE-37/39/51/59..61`, `AC-MK-15 #1-3, #5`)** | **WATCH** | `4/4` seeds `0` `AC-RE-37` viol (`ΔM/M ∈ [-1.52%, +4.72%]`, converging to `-0.02%..+0.41%/yr` in Decade 5); `|gap|_max <= 4.54e-7`; `7/7` Great Sects `thriving` (`0` insolvent/hoard); pool `>= 2.42s`; Pawn `<= 25%`; T1 afford PASS. **Watch:** `ceiling_streak = 197/200s` on `pill4/5`, `special1`, `artifact6`. | `ΔM/M ∈ [-2%, +5%]`, `|gap| < 1e-6`, pool `>= 2s`, prices `0.90–1.15` |
| **Auctions & `_HOUSE_CATS` (`AC-MK-15 #4`)** | **NEEDS TUNING** | Core 5 T2–T3 clear **`64.4% >= 2`** at `1.214×` (**PASS**); T4 clears **`39.1%–48.9% >= 1`** (**PASS**, though `T4 artifact` is `11.5%` vs `T4 storage` `81.2%`); **All-kind T2–T3 = `37.6%–40.5%` (FAIL)** due to uniform `1/8` `_HOUSE_CATS` flooding `47.5%` calling-gated niche lots (`beast_egg 0.0%`). | T2–T3 `>= 50%` (`>=2` bidders), T4 `>= 25%` (`>=1`), hammer `0.95–1.25×` |
| **Living World Realm Census & Beasts (`AC-CG-54/69`)** | **NEEDS TUNING** | `npc_step_chance` (`p_step`) & `npc_cohort` (`70.5%/68.8%/27.8%` all-edges) **PASS**; living total locked at `5,000`. **FAIL on census stability:** Y50 shifts to `[3503, 1189, 262, 42, 5]` (`R1 +41%`, `R2 +37%`, `R3 +54%`, `R4` up to `8`) and `96%–100%` Stage-3 monoculture due to realm-flat `N_stage = 14` + high-realm `econ_mult` (`1.36–1.61×`). Beasts: `72` (`48` owned / `24` released); `S4b_beasts` stub. | `[3936, 844, 191, 27, 3]` steady pyramid; `p_step` `1/8, 1/12, 1/15, 1/20` |
| **Player Autoplay Pacing (`autoplay.gd`)** | **WATCH** | `6/6` full lives finished cleanly with `0` crashes/exploits; healthy LT bounds (`74–408` R0, `1,165–2,733` R1). **Watch:** `HerbFit` home mismatch caused `2/3` `tong_mon` lives to log `0` crafts (`DanDao 0`) and stretched `Kim Tủy Quả` to `~75y` (`1` pill attempt at `FE→CF`, `0/3` reached `CF`). Autoplay bot does not exercise M1/M3 sinks yet. | `0.70 / 0.70` edge gates (`QR→FE`, `FE→CF`), `3` brews/step |
| **M2/M3 Systems & Cast Ratings (`dao.json`, `cast_ratings.json`, M1/M2 Data)** | **WATCH** | `dao.json` 12 Ways: **100% PASS** (`0` W-outliers, `W/pt 1.947–1.997 >= 1.86`, `6` open `>= 6`, `52/52` capstones depth `11–13 >= 10` with tradeoffs, max `cult_speed = 7.2% <= 10%`). Zero refining/talisman/pawn arbitrage loops. **Watch:** `0/202` cast `R2–R4` hold a Way at Y0 (`build_generator.gd:653`); `R4` `thoi_khinh_hong` (`108,950`) sits only `+734` Elo below R4 ladder ceiling (`109,684`). | `dao.md` D1–D3 lints; clean `cast_ratings.json` ladder headroom |

---

## 2. Probe 1: 200-Season (50-Year) Macro Economy, Solvency & `_HOUSE_CATS` Audit

**Command pattern** (4 seeds: primary `101, 202, 303` + direct M1 baseline comparison seed `11`; matching `m1-macro-sink-calibration.md` `--ratings off`, `5,000` cultivators):
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . -s res://tools/balance/world_sim.gd -- --seed <S> --years 50 --burn-in-years 10 --solvency-years 50 --ratings off --out none --json
```
*(With Tier 2A/2B/2C native `world_core`, each 200-season run built 5,000 cultivators in `3.9–4.2 s` and completed end-to-end in `29.3–32.0 s` wall clock, `78.2–88.1 ms/season`.)*

### 2.1 Macro Money Supply, Conservation & Sinks (Years 1–50; Post-Burn-In Years 11–50)

| Seed | `M_0` | `M_200` (`M_end/M_0`, Drift) | Decade 5 Growth/yr | Post-BI `ΔM/M` Min..Max (`AC-RE-37` viol) | `|gap|_max` (`< 1e-6`) | Post-BI Mint / Burn / Net (`LT/s`) | `burn_stone` / `burn_works` / `burn_craft` (`LT/s`) | `Tr%` (`AC-RE-59` `10–40%`) | `AC-RE-60` Max Ratio (viol) | `d_scale` (`AC-RE-51` `0.5–3.0`) |
|---:|---:|---|---:|---|---:|---|---|---:|---|---|
| **101** | 1,818,578 | 4,979,257 (`2.738×`, `+173.8%`) | `+0.41%` | `-1.04%..+4.72%` (**0**) | `4.54e-07` | 175,991 / 165,320 / `+10,671` | 82,769 / 73,463 / 8,464 | `11.1–16.0%` | `0.716` (**0**/56) | `0.68–1.90` PASS |
| **202** | 1,874,545 | 4,507,588 (`2.405×`, `+140.5%`) | `+0.38%` | `-1.05%..+3.45%` (**0**) | `3.52e-07` | 176,068 / 168,508 / `+7,560` | 86,142 / 72,984 / 8,808 | `12.6–15.8%` | `0.710` (**0**/56) | `0.68–1.89` PASS |
| **303** | 1,814,533 | 4,412,532 (`2.432×`, `+143.2%`) | `+0.06%` | `-1.52%..+3.87%` (**0**) | `3.35e-07` | 175,675 / 168,216 / `+7,459` | 86,740 / 72,360 / 8,500 | `11.9–16.0%` | `0.734` (**0**/56) | `0.68–1.90` PASS |
| **11** *(M1 ref)* | 1,827,638 | 4,340,469 (`2.375×`, `+137.5%`) | `-0.02%` | `-1.39%..+3.76%` (**0**) | `3.53e-07` | 175,982 / 168,685 / `+7,298` | 86,563 / 72,701 / 8,847 | `12.0–16.2%` | `0.737` (**0**/56) | `0.68–1.89` PASS |
| *M1 Baseline S11 (`400s`)* | *1,827,638* | *3,847,014 (`2.105×`, y100)* | *—* | *-1.95%..+3.42% (0)* | *4.18e-07* | *163,678 / 161,765 / +1,913* | *78,492 / 74,085 / 8,444* | *12.7–16.2%* | *1.185 (1)* | *0.68–1.89 PASS* |

**Key Macro Observations:**
- **Convergence trajectory is healthy:** Nearly half of total 50-year `M` growth occurs during the 10-year burn-in (`M: 1.82M → 3.17–3.30M`, `+5.7–6.1%/yr`) while fresh mines deplete from `~200k LT/s` toward steady-state `~161k LT/s`. Post-burn-in decade growth decelerates cleanly on every seed: Decade 2 `+1.62–2.12%/yr` → Decade 3 `+0.84–1.26%/yr` → Decade 4 `+0.27–0.44%/yr` → Decade 5 **`-0.02% to +0.41%/yr`**.
- **Comparison vs M1 Seed 11:** Post-M2/M3 Seed 11 sits `+12.8%` higher at Year 50 (`4.34M`) than M1's Year 100 endpoint (`3.85M`), because `burn_stone` rose `+10.3%` (`78.5k → 86.6k LT/s`) alongside the larger `R1/R2/R3` cohort while fresh-mine years 11–50 average `176k LT/s` (vs 90-year average `163.7k LT/s`). By Decade 5 (`y1240–1250`), Seed 11 minted `160,990/s` vs burned `161,201/s` (net `-211/s`, fully equilibrated).
- **Sect solvency & war resilience (`4/4` PASS):** Across all 4 seeds and all 5 decade snapshots, **`7/7` Great Sects** stayed `active` and `thriving` (`0` strained, `0` collapsing, `0` fallen, `0` negative treasuries; ending treasuries `37,107–141,033 LT`; `13–15` wars declared per 50 years). Minor sects remained stable at `47–48` active (`loyal: 28–39`, `restless: 7–20`, `defiant: 0–1`).

### 2.2 200-Season Solvency Gate (`AC-MK-15`) & Regional Price Stability

| Seed | Pool Min Cover (War Min) [`<2s`] | Pawn Max Cap% (Breach) | Pills `p=1` (Reg Max `<=3.5×`) | Talismans 3-Slip (Reg Max `<=3.5×`) | Fair T2–3 `>=2`% (All; Core 5) | Fair T4 `>=1`% (`>=25%`) | Mean Hammer (`0.95–1.25×`) | T4 Unique `bv=20%` / Max% | Ceiling Streak Max (of 200s) |
|---:|---|---:|---|---|---|---|---|---|---:|
| **101** | `2.44s` (`2.48s`) [0] | `25.0%` (0) | `1.69..3.00×` (`3.37×`) | `0.72..1.80×` (`2.17×`) | **39.6%** (`193/487`) | **48.9%** (`22/45`) | `1.157×` | `19.14% / 27.51%` | **197** |
| **202** | `2.42s` (`2.47s`) [0] | `25.0%` (0) | `1.69..3.00×` (`3.31×`) | `0.72..1.80×` (`2.19×`) | **37.6%** (`184/489`) | **39.1%** (`18/46`) | `1.151×` | `18.56% / 26.69%` | **197** |
| **303** | `2.46s` (`2.46s`) [0] | `25.0%` (0) | `1.69..3.00×` (`3.30×`) | `0.72..1.80×` (`2.18×`) | **40.5%** (`194/479`) | **41.2%** (`21/51`) | `1.161×` | `19.18% / 27.57%` | **197** |
| **11** | `2.47s` (`2.58s`) [0] | `25.0%` (0) | `1.69..3.00×` (`3.26×`) | `0.72..1.80×` (`2.19×`) | **36.6%** (`178/486`) | **40.0%** (`18/45`) | `1.148×` | `19.04% / 27.37%` | **197** |

**Regional Price Ceiling Diagnosis (`P1` Finding):**
- While low-tier consumer bands stay healthy (`pill1: 0.97–0.99`, `herb1: 0.88`, `herb2: 0.88–0.98`, `beast1: 0.77–0.80`), **high-tier bands pin at/above `p_max` from Season 3 onward (`ceiling_streak_max = 197/200`)** on every seed:
  - Demand-weighted world mean by kind at Year 50 (design band `0.90–1.15`): `herb 0.91–0.97` (in-band), `beast 0.81–0.86` (slightly soft), **`ore 1.32–1.36`**, **`talisman 1.36–1.45`**, **`artifact 1.40–1.54`**, **`pill 1.56–1.67`**, **`special 2.12–2.17`** (market range `0.50..3.88`).
  - Specific pinned bands (Seed 101 / Seed 11 at Year 50): **`pill5 = 2.500`** (hard-capped at `p_maxeff = 2.5`), **`special1 = 2.482–2.585`** (`>= p_max = 2.5`), **`pill4 = 2.246–2.254`** (`> p_max = 1.8`), **`artifact6 = 1.922–2.198`** (`> p_max = 1.6`), **`talisman4 = 1.722–1.723`** (`~p_max = 1.8`).
  - **Root cause:** Compounding effect of `R3/R4` census inflation (`+48–63%` Nguyên Anh at `325 LT` basket, `+33–167%` Hóa Thần at `2,500 LT` basket) plus `special1` structural shortage (`wmix.special = 0.30` + `bmix.special = 0.10` + high-tier craft demand vs limited rarity-1 special supply).

### 2.3 `_HOUSE_CATS` Auction Mix Audit (`src/gameplay/economy/market_auctions.gd:40-49, 3062`)

Aggregated across primary seeds `101, 202, 303` (`264` Great-Seat auctions, `1,455` T2–T3 + `142` T4 fair-reserve lots):

| Tier & Group | Lot Kind | Lots (`n`) | Share of Tier | Cleared `>=1` | Cleared `>=2` | Mean Hammer (`V_app`) | Diagnosis |
|---|---|---:|---:|---:|---:|---:|---|
| **T2–T3 Core (5 kinds)** | `diagram_manual` | 184 | 12.6% | 138 (75.0%) | **93 (50.5%)** | `1.187×` | PASS (`>= 50%`) |
| | `talisman` (*Phù Bảo*) | 178 | 12.2% | 79 (44.4%) | 72 (40.4%) | `1.172×` | Solid multi-bid when eligible |
| | `pill` (House elixir) | 171 | 11.8% | 171 (100.0%) | **171 (100.0%)** | `1.299×` | PASS (0–1 per Great Seat) |
| | `storage` (`r 3..4`) | 123 | 8.5% | 87 (70.7%) | **82 (66.7%)** | `1.217×` | PASS (1/3 of draws roll T4) |
| | `artifact` (`T2..T3`) | 108 | 7.4% | 84 (77.8%) | **74 (68.5%)** | `1.123×` | PASS (1/3 of draws roll T4) |
| **Core 5 Subtotal** | *5 core combat/prog kinds* | **764** | **52.5%** | **559 (73.2%)** | **492 (64.4%)** | **`1.214×`** | **PASS (`64.4% >= 50%`)** |
| **T2–T3 Niche (4 kinds)** | `artifact_blueprint` | 182 | 12.5% | 73 (40.1%) | 38 (20.9%) | `1.072×` | Calling-gated (`luyen_khi`) |
| | `insect_brood` | 173 | 11.9% | 95 (54.9%) | 33 (19.1%) | `1.002×` | Calling-gated (`ngu_thu`) |
| | `talisman_pattern` | 163 | 11.2% | 40 (24.5%) | 8 (4.9%) | `0.977×` | Calling-gated (`phu_luc`) |
| | `beast_egg` | 173 | 11.9% | 4 (2.3%) | **0 (0.0%)** | `0.900×` | Calling-gated (`ngu_thu` + slot) |
| **Niche 4 Subtotal** | *4 calling-gated kinds* | **691** | **47.5%** | **212 (30.7%)** | **79 (11.4%)** | **`1.020×`** | **Uniform `1/8` `_HOUSE_CATS` flood** |
| **All T2–T3 Combined** | *All 9 kinds* | **1,455** | **100.0%** | **771 (53.0%)** | **571 (39.2%)** | **`1.161×`** | **FAIL (`39.2% < 50%`)** |
| **T4 Rare** | `artifact` (`T4`) | 78 | 54.9% | 9 (11.5%) | 1 (1.3%) | `0.920×` | Element/slot-gated + high `V_app` |
| | `storage` (`r = 5`) | 64 | 45.1% | 52 (81.2%) | 31 (48.4%) | `1.131×` | Universal R3/R4 upgrade |
| **T4 Subtotal** | *All T4 Great-Seat lots* | **142** | **100.0%** | **61 (43.0%)** | **32 (22.5%)** | **`1.100×`** | **PASS (`43.0% >= 25%`)** |

**Weight Rebalance Projection (verified from empirical per-kind clear rates):**
Notice a crucial subtlety: at Great Seats (`market_auctions.gd:3065, 3101`), `artifact` rolls `tier ∈ [2, 4]` and `storage` rolls `rarity ∈ [3, 5]`, so **`1/3` of `artifact` and `storage` draws enter the T4 bucket** rather than T2–T3! Consequently:
- **Current uniform `1/8` (`12.5%` each):** Niche share of T2–T3 = `48.1%` → predicted `38.9%` (measured `39.2%`, **FAIL**).
- **Copying `showcase.category_weights` verbatim** (`artifact:36, phu_bao:12, storage:12, diagram_manual:12, artifact_blueprint:10, talisman_pattern:8, beast_egg:5, insect_brood:5`): Niche T2–T3 = `29.4%` → predicted **`49.7%`** (**borderline FAIL!**).
- **Recommended `auction.house_category_weights` in `economy.json`** (`artifact: 38..40, storage: 15..16, diagram_manual: 13..14, phu_bao: 12, artifact_blueprint: 6..8, insect_brood: 5..6, talisman_pattern: 4..5, beast_egg: 3`): cuts niche T2–T3 share to **`20%–24%`** and lifts aggregate Fair-Reserve T2–T3 `>=2` clearing to **`53.0%–55.8%`** (**PASS** with comfortable headroom while preserving every niche category in Great-Seat rotation).

---

## 3. Probe 2: Living World Demographics, Realm Census & NPC Cohort Funnel

**Commands run:**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . -s res://tools/balance/world_census.gd -- --seed <S> --size 5000 --years 50 --every 10 --burn 10 --ratings off --json
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . -s res://tools/balance/npc_cohort.gd -- --size 200 --seed 7 --max-seasons 1600 --ratings off --json
```

### 3.1 50-Year Living Realm Census (`world_census.gd`, `5,000` Cultivators, 3 Seeds)

| Seed | Year | Living | `R0` Luyện Khí (`3,936`) | `R1` Trúc Cơ (`844`) | `R2` Kết Đan (`191`) | `R3` Nguyên Anh (`27`) | `R4` Hóa Thần (`3`) |
|---:|---:|---:|---:|---:|---:|---:|---:|
| **Target** | *Steady* | *5,000* | **3,936** | **844** | **191** | **27** | **3** |
| **101** | Y0 | 5,000 | 3,935 (0%) | 844 (0%) | 191 (0%) | 27 (0%) | 3 (0%) |
| **101** | Y10 | 5,000 | 3,710 (-6%) | 1,028 (+22%) | 222 (+16%) | 36 (+33%) | 4 (+33%) |
| **101** | Y50 | 5,000 | **3,509 (-11%)** | **1,195 (+42%)** | **251 (+31%)** | **41 (+52%)** | **4 (+33%)** |
| **202** | Y10 | 5,000 | 3,709 (-6%) | 1,030 (+22%) | 220 (+15%) | 34 (+26%) | 7 (+133%) |
| **202** | Y50 | 5,000 | **3,487 (-11%)** | **1,203 (+43%)** | **262 (+37%)** | **40 (+48%)** | **8 (+167%)** |
| **303** | Y10 | 5,000 | 3,721 (-5%) | 1,018 (+21%) | 222 (+16%) | 36 (+33%) | 3 (0%) |
| **303** | Y50 | 5,000 | **3,512 (-11%)** | **1,168 (+38%)** | **273 (+43%)** | **44 (+63%)** | **3 (0%)** |

### 3.2 Gate Arrival Rates (`world_census.gd`, Years 11–50) & Isolated Funnel (`npc_cohort.gd`, `n=200`, 400 Years)

| Gate | Target `mean_p` | Census `mean_p_step` (3 Seeds) | Census `fated_share` (3 Seeds, `n` arrivals) | `npc_cohort` No-Edge (`mean_p` / Reached) | `npc_cohort` All-Edges (`e=1`, Target `70/70/30/20%`) |
|---|---:|---:|---|---|---|
| **Gate 0 (`QR→FE`)** | `0.1250` (1/8) | `0.1240–0.1242` (`0.99×`) | `11.96–13.13%` (`1,798–1,856`) | `0.1230` / `29/200` (`14.5%`) | `141/200` (**`70.5%`**) |
| **Gate 1 (`FE→CF`)** | `0.0833` (1/12) | `0.0791–0.0797` (`0.95–0.96×`) | `6.88–10.13%` (`538–565`) | `0.0780` / `1/29` (`3.4%`) | `97/141` (**`68.8%`**) |
| **Gate 2 (`CF→NS`)** | `0.0667` (1/15) | `0.0598–0.0626` (`0.90–0.94×`) | `5.06–7.92%` (`79–101`) | `0.0590` / `0/1` (`0.0%`) | `27/97` (**`27.8%`**) |
| **Gate 3 (`NS→DT`)** | `0.0500` (1/20) | `0.0320–0.0394` (`0.64–0.79×`) | `0.00–7.69%` (`8–13`) | `0.0320` / `0/0` (`0.0%`) | `3/27` (`11.1%`, 400y cutoff) |

### 3.3 Root-Cause Diagnosis: Why `R1–R4` Surged Despite On-Target `p_step` (`P1` Finding)

A read-only diagnostic run (`Seed 101`, `Y0 → Y10 → Y50`) proved that **M2 Progression Edges (`p_step`) and M3 Ways are NOT causing the census surge** — `mean_p_step` is `0.90–0.99×` of target! Instead, the root cause is **realm-flat `npc_cultivation_seasons_per_stage = 14` (`world_generation.json:613`) interacting with post-M1 `econ_mult`**:

- **Measured Year 10 live `econ_mult = (1 + prov) × (1 + stone_boost)` (after `WorldDB.flush_econ_fields()`):**
  - `R0`: `1.204×` (`prov 0.131`, `sb 0.064`, `0.1%` at cap) → 3 stages take **`8.7` yrs**
  - `R1`: `1.203×` (`prov 0.130`, `sb 0.064`, `0.0%` at cap) → 3 stages take **`8.7` yrs**
  - `R2`: `1.361×` (`prov 0.146`, `sb 0.187`, `9.3%` at cap) → 3 stages take **`7.7` yrs**
  - `R3`: `1.537×` (`prov 0.146`, `sb 0.340`, **`54.1%` at full +50% cap**) → 3 stages take **`6.8` yrs**
  - `R4`: `1.610×` (`prov 0.150`, `sb 0.400`, **`80.0%` at full +50% cap**) → 3 stages take **`6.5` yrs**
- **Two compounding consequences:**
  1. **Year 0–10 Bottleneck Tsunami:** `WorldBuilder` seeds balanced stages at Year 0 (`R0: [984, 1143, 1073, 735]`, `R1: [281, 286, 223, 54]`, `R2: [84, 61, 43, 3]`, `R3: [10, 7, 10, 0]`). Because 3 stage steps finish in `6.8–8.7` years, ALL `3,200` R0, `790` R1, `188` R2, and `27` R3 in stages `0–2` slam into Stage 3 within Decade 1 and roll fresh `bt_fate`, creating a `+35%–70%` demographic wave into long-lived upper realms that persists for centuries.
  2. **Stage-3 Monoculture:** By Year 50, Stage distributions collapse to `R0: [117, 129, 116, 3163]` (**89.7%** Stage 3), `R1: [21, 14, 9, 1112]` (**96.2%**), `R2: [1, 0, 1, 263]` (**99.2%**), `R3: [0, 0, 0, 47]` (**100.0%**), `R4: [0, 0, 0, 7]` (**100.0%**). Every elder in the world becomes Đại viên mãn within ~7 years of entering a 500–2,000 year realm.

### 3.4 Spirit Beast & Insect Colony World Population (`Seed 101`)
- **Spirit Beasts (`is_beast == true`):** `72` living at Year 0 (`21` authored + `51` procedural NPC-owned; `0` wild; realms `[59, 9, 4, 0, 0]`) → `72` living at Year 50 (`48` owned, `24` released/ownerless upon master death; realms `[52, 15, 5, 0, 0]`). `S4b_beasts` (`world_ticker.gd:844`) remains a reserved no-op stub (`0.000 ms`), so wild beasts are encounter-spawned on demand rather than maintained via `B_r` in `WorldDB`.
- **NPC Insect Colonies:** `23` active at Year 0 → `20` at Year 10 → `13` at Year 50 (gradual attrition as founding NPC keepers die without intake replacement).

---

## 4. Probe 3: Player Progression & Autoplay Economy (`tools/balance/autoplay.gd`)

Six full lives executed across 3 seeds (`101, 202, 303`), all 3 origins (`tan_tu`, `gia_toc`, `tong_mon`), both `--edge on` / `--edge off`, and a 5-element root arm (`--elements 5`), with `--tribulation on --world 100 --max-turns 2500 --json`:

| Arm (Seed / Origin / Edge) | Spiritual Root (`n_eff`) | Final Realm & Age | Arrived (`R0` / `R1`) | Reached `R1` | Pill Attempts & Odds (`R0` / `R1`) | Max LT | Đan Đạo / Crafts | Builds / Refines / Trips | Home State |
|---|---|---|---:|---:|---|---:|---:|---|---|
| `101 / tan_tu / on` | Single Metal 60 (`1.0`) | Trúc Cơ ĐVM (`200.0`) | `38.8` / `145.5` | `91.0` | `R0`: 3 (`31.9/28.9/30.9%`) · `R1`: **1** (`23.4%`) + 1 bare | 1,165 | 4 / 49 | 5 / 1 / 6 | `res g3 3/4` |
| `101 / gia_toc / on` | Single Metal 60 (`1.0`) | Luyện Khí ĐVM (`120.0`) | `34.8` / — | — | `R0`: 2 (`31.9/28.9%`) + 3 bare | 105 | 3 / 28 | 0 / 19 / 0 | `res g1 0/2` |
| `101 / tong_mon / on` | Single Metal 60 (`1.0`) | Trúc Cơ ĐVM (`200.0`) | `29.3` / `52.8` | `30.3` | `R0`: 1 (`31.9%`, gift) · `R1`: **1** (`23.4%`) + 2 bare | 2,632 | **0 / 0** | 9 / 10 / 0 | `sect g2 3/3` |
| `202 / tong_mon / on` | Single Metal 42 (`1.0`) | Trúc Cơ ĐVM (`200.0`) | `24.0` / `46.3` | `27.5` | `R0`: 2 (`32.8/29.8%`) · `R1`: **1** (`24.3%`) + 2 bare | 2,733 | 4 / 53 | 10 / 0 / 0 | `sect g2 3/3` |
| `303 / tan_tu / off` | Single Metal 48 (`1.0`) | Luyện Khí ĐVM (`120.0`) | `40.8` / — | — | `R0`: 1 (`11.9%`) + 3 bare | 74 | 3 / 26 | 0 / 7 / 0 | `res g1 0/2` |
| `202 / tong_mon / on (5-el)` | Five-element 60 (`5.0`) | Luyện Khí ĐVM (`120.0`) | `39.8` / — | — | `R0`: 3 (`33.1/30.1/32.1%`, gifts) + 3 bare | 408 | **0 / 0** | 2 / 15 / 0 | `sect g1 2/2` |

**Autoplay Pacing & Economy Findings:**
- **Player spirit-stone balance is clean (no runaway faucets or deadlocks):** Peak purse stays strictly bounded (`74–408 LT` in R0, `1,165–2,733 LT` in R1) with natural mission/formation/refining/rent sinks (`0` mercy soft-locks, `0` infinite loops).
- **Climb speed matches `AC-CG-33/33a`:** All 6 lives reached Luyện Khí Đại viên mãn by age `24.0–40.8` (`8–25` years elapsed, well under the `60`-year ceiling, including 5-element root at `23.8` years).
- **`HerbFit` friction at Trúc Cơ (`FE→CF`) & sect seats (`P2` Watch):**
  1. All three R1 lives (`101_tantu`, `101_tongmon`, `202_tongmon`) got only **1** `Ngưng Nguyên Đan` attempt over `109–154` years of Trúc Cơ life (`0/3` reached Kết Đan). Verbose trace on `101_tantu` showed `Kim Tủy Quả >= 42y x2 growing (67.7 y left)` because `HerbFit.fit` (`herb_field.gd:132`) slows non-matching herbs at suboptimal settlements, turning a `42`-year recipe into `~75` years (`B = 1` instead of `canh-gioi.md`'s `B = 3`).
  2. Two of three `tong_mon` lives (`101_tongmon`, `202_el5`) recorded **`Đan Đạo = 0, crafts = 0`** because their starting sect seat failed `HerbFit.plantable` for `hoang_tinh_sam`/`ngung_khi_thao` and `autoplay.gd` never relocates home.
- **Harness coverage note:** `autoplay.gd` currently exercises cultivation, alchemy, formations, residence upgrades, and basic `phi_kiem` refining — it does **not** yet exercise M1/M3 player sinks (talismans, spirit beasts/insects, auctions/barter, or The Way glimpses).

---

## 5. Probe 4: M2 + M3 System Outlier & `cast_ratings.json` Audit

### 5.1 `assets/data/dao.json` (12 Flagship Ways — **100% PASS on Formulas D1/D2 Lints**)

- **Catalogue & Glimpse Invariant:** `12` Ways total = **`6` open** (`am_duong, can_khon, hon, kiem, nghich, thoi`, meeting `dao_open_min = 6`) + **`6` root-gated** (`hoa, kim, moc, tho, thuy` at element purity `>= 30`; `loi` at variant purity `>= 30`). Constants match `dao.md` Locked Ruling A1 (`dao_node_cost = 2`, `dao_premium = 1.0`, `dao_capstone_depth = 10`, `dao_rate_cap_pct = 10.0`, `npc_dao_chance = 0.5`, `npc_dao_share = 0.25`).

| Way ID | Category | Gate | Nodes (`R/s/N_st/M/m/K`) | Small W (`1.92–2.88`) | Notable W (`12.8–19.2`) | Priced `W/pt` (`>= 1.86`) | All `W/pt` | Min K Depth (`>= 10`) | `cult_speed` (`<= 10%`) | Notable Full-Way Stat Totals |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---|
| `am_duong` | heaven | Open | 149 (`10/104/15/5/10/4`) | 2.39–2.40 | 15.92–16.00 | **1.989** | 1.733 | 13 | 0.0% | Balanced Cold/Fire/Light/Chaos |
| `can_khon` | heaven | Open | 148 (`10/103/15/5/10/4`) | 2.36–2.40 | 15.90–16.00 | **1.992** | 1.735 | 13 | 0.0% | `resist_pen 515%`, `travel_spd 186.5%`, `tal_pwr 58.5%` |
| `hoa` | element | `hoa>=30` | 150 (`10/104/15/5/10/5`) | 2.28–2.40 | 15.93–16.00 | **1.980** | 1.714 | 13 | 0.0% | `resist_pen 360%`, `pill_eff 41.2%`, `alch +14.3` |
| `hon` | soul | Open | 148 (`10/103/15/5/10/4`) | 2.34–2.40 | 15.88–16.00 | **1.977** | 1.721 | 13 | 0.0% | `comp_pwr 132%`, `comp_spd 60%`, `x_soul 80` |
| `kiem` | arms | Open | 158 (`10/111/15/5/10/6`) | 2.37–2.40 | 15.93–16.00 | **1.947** | 1.686 | 11 | 0.0% | Sword crit/speed/pierce/body |
| `kim` | element | `kim>=30` | 148 (`10/102/15/5/10/5`) | 2.37–2.40 | 15.91–16.00 | **1.997** | 1.726 | 13 | 0.0% | `resist_pen 400%`, artifact/block |
| `loi` | element | `loi>=30` (var) | 148 (`10/103/15/5/10/4`) | 2.40–2.40 | 15.94–16.00 | **1.996** | 1.738 | 13 | 0.0% | Lightning crit/speed/resists |
| `moc` | element | `moc>=30` | 149 (`10/104/15/5/10/4`) | 2.39–2.40 | 15.92–16.00 | **1.989** | 1.733 | 13 | 0.0% | `comp_pwr 103%`, `herb_growth 17.7%` |
| `nghich` | rules | Open | 148 (`10/103/15/5/10/4`) | 2.40–2.40 | 15.90–16.00 | **1.996** | 1.738 | 13 | 0.0% | Counter-rules combat |
| `tho` | element | `tho>=30` | 149 (`10/104/15/5/10/4`) | 2.37–2.40 | 15.94–16.00 | **1.987** | 1.732 | 13 | 0.0% | `resist_pen 240%`, defense/wards |
| `thoi` | heaven | Open | 148 (`10/103/15/5/10/4`) | 2.37–2.40 | 15.84–16.00 | **1.992** | 1.735 | 13 | **7.2%** | `cult_spd 7.2%`, `herb_gr 45%`, `life 21.7%`, `pill 16%` |
| `thuy` | element | `thuy>=30` | 149 (`10/104/15/5/10/4`) | 2.34–2.40 | 15.94–16.00 | **1.979** | 1.725 | 13 | 0.0% | `travel_spd 163.9%`, Cold/Water |

- **Zero structural/W-budget defects:** `0` unreachable nodes, `0` small/notable W outliers, tight `2.6%` W/pt spread (`1.947–1.997`), and all `52` capstones (`46` Keystones + `6` Enablers) carry explicit mechanical tradeoffs at BFS depth `11–13 >= 10`.
- **Minor design watch (`P2`):** `thoi` (open Way) bundles all four out-of-combat progression stats (`cultivation_speed_pct +7.2%`, `herb_growth_pct +45%`, `lifespan_pct +21.7%`, `pill_effect_pct +16%`) in one Way, making it the clear macro-progression favorite if players dip its facets (though `herb_growth_pct` and `lifespan_bonus` are damped by `bonus_curves`).

### 5.2 `assets/data/cast_ratings.json` (`1,769` Entries = `1,748` Cast + `21` Authored Beasts) & NPC Way Audit

| Cohort & Realm | `n` | Anchor `A_r` | Ladder Bounds | Min | Median | Mean (`SD`) | Max | Headroom to Ceil | Cross-Anchor / Outlier Notes |
|---|---:|---:|---|---:|---:|---|---:|---:|---|
| Cast `R0` | 914 | `1,000` | `[-27,185, 28,075]` | `-18,501` | `-5,926` | `-5,805` (`3,462`) | `7,093` | `+20,982` | `0 > A_1`; clean |
| Cast `R1` | 632 | `21,379` | `[-4,408, 49,329]` | `-2,657` | `12,036` | `12,385` (`5,681`) | `29,961` | `+19,367` | `0 > A_2`; `2 < A_0` (weak Tier-C) |
| Cast `R2` | 173 | `43,347` | `[19,546, 70,029]` | `24,324` | `36,321` | `36,733` (`6,724`) | `65,013` | `+5,016` | `luc_thanh_sam` (`65,013`, `+4.2σ`, `430` below `A_3`) |
| Cast `R3` | 27 | `65,443` | `[42,284, 88,908]` | `47,933` | `59,026` | `60,990` (`7,694`) | `85,200` | `+3,708` | `cu_thuy_bach` (`85,200`, `+3.1σ`, `2,581` below `A_4`) |
| Cast `R4` | 2 | `87,781` | `[64,056, 109,684]` | `102,165` | `105,557` | `105,557` (`4,798`) | **`108,950`** | **`+734`** | **`thoi_khinh_hong` near R4 ladder ceiling!** |
| Beasts `R0–R2` | 21 | *companion* | *same* | `-3,056` | `-1,011 / 8,968 / 24,268` | — | `24,446` | `+28.8k..+45.6k` | Expected (`beast_base_share = 0.35`, companion role) |

- **Cast Way-Holder Audit (`P1` Finding):** Joining `cast_ratings.json` against `PRECOMPUTE_SEED = 0` worldgen revealed **`0 / 202` (`0.0%`)** of living authored `R2/R3/R4` cast members (`0/173` R2, `0/27` R3, `0/2` R4) hold a Way at Year 0! Only `13` procedural R2 NPCs hold a Way at start (`all_way_by_r = [0, 0, 13, 0, 0]`), because `src/gameplay/build/build_generator.gd:653` explicitly gates `DaoWay.npc_roll_way()` behind `created_by != "cast"` while `world_history.json` currently authors `0` Ways on cast elders. By Year 10, newly promoted NPCs accumulate `28` R2 / `7` R3 / `3` R4 Ways — creating an awkward world-consistency inversion where iconic founding Grand Elders (`thoi_khinh_hong`, `mac_quy_khu`, `cu_thuy_bach`) lack Ways on Day 1 while fresh breakthrough NPCs immediately wield them.
- **M1/M2 Craft & Companion Arbitrage Audit (`PASS`):**
  - `Refinery` (`src/gameplay/crafting/refinery.gd:342`, `base_fuel_rate = 0.85`), `Talismans` (`ink_frac = 0.625`), `Pawn`/`Barter`/`Showcase` ladder (`0.55 < 1.15 < 1.215 < 1.25 < 1.80`), and `Spirit Beasts`/`Insects` upkeep (`feed_lt_by_season = [2, 10, 75, 500, 3750]`, `12.5–20.0%` of realm mission pay; `stone_substitute_mult = 3.5×`) show **zero infinite-stone or buy-craft-sell arbitrage exploits**.

---

## 6. Ranked Findings & Recommended Candidate Knobs (Awaiting User Decision)

*(No code or data files were modified. Every candidate range below is ready for user sign-off before opening a tuning lane.)*

| Priority | Finding | Exact File & Knob / Symbol | Current Value | Recommended Candidate Range & Expected Impact |
|---|---|---|---|---|
| **P1** | **Great-Seat Auction T2–T3 `>=2` clearing (`37.6–40.5%`) fails `>= 50%` gate** because `_HOUSE_CATS` is hardcoded uniform `1/8` (`47.5%` calling-gated niche lots; `beast_egg` clears `0.0%`) | `src/gameplay/economy/market_auctions.gd:40-49, 3062` (`_HOUSE_CATS`) → externalize to `assets/data/economy.json` (`auction.house_category_weights`) | Uniform `12.5%` each across 8 categories (and `1/3` of `artifact`/`storage` roll T4) | Move weights to `economy.json:auction.house_category_weights`, e.g. `{artifact: 38..40, storage: 15..16, diagram_manual: 13..14, phu_bao: 12, artifact_blueprint: 6..8, insect_brood: 5..6, talisman_pattern: 4..5, beast_egg: 3}`. Modeled T2–T3 `>=2` rises to **`53%–56%`** (PASS). |
| **P1** | **50-year realm census drift (`R1 +41%`, `R2 +37%`, `R3 +54%`, `R4` up to `8`) & `96%–100%` Stage-3 monoculture** caused by realm-flat `N_stage = 14` × post-M1 high-realm `econ_mult` (`1.20–1.61×`), rushing all realms `0→3` in `6.5–8.7` years | `assets/data/world_generation.json:613` (`tick.npc_cultivation_seasons_per_stage`) & `src/gameplay/world/world_ticker.gd:263, 648` | Scalar `14` seasons/stage across all 5 realms | Replace scalar `14` with **per-realm array** (or scale factor) aligned to realm lifespan (`120 / 200 / 500 / 1,000 / 2,000` yrs), e.g. **`[18, 28, 60, 120, 220]`** seasons/stage (at live `econ_mult 1.2–1.6×`, yields `~11 / 17 / 33 / 59 / 102` yrs to reach peak stage — eliminating both the Decade-1 bottleneck tsunami and the Stage-3 monoculture). *(Requires `/propagate-design-change` on `living-world-tick.md` Formulas A.)* |
| **P1** | **High-tier regional price ceilings pinned `197/200` seasons** (`pill5 = 2.50`, `special1 = 2.58`, `pill4 = 2.25`, `artifact6 = 2.20`, pushing world means `special 2.15`, `pill 1.63`, `artifact 1.46` above `0.90–1.15`) | `assets/data/economy.json` (`demand.wmix.special`, `classes.bmix.special`, `crafted.v_lo` / workshop capacity) + upstream `R3/R4` census fix above | `wmix.special = 0.30`, `bmix.special = 0.10`, `pill4/5` demand inflated by `+50%` `R3/R4` census | First apply the `R3/R4` census fix above (cuts `pill4/5` demand `~35%`), then re-measure `special1` & `pill4/5`; if `special1` still pegs `>= 2.5`, trim `demand.wmix.special` to **`0.18–0.22`** (ore `0.78–0.82`) or increase rarity-1 special site output in `map_resources.json`. |
| **P1** | **`0/202` living authored cast `R2–R4` NPCs hold a Way at Year 0** (`0/27` Nguyên Anh, `0/2` Hóa Thần) while procedural R2s and Year-10 newcomers do | `src/gameplay/build/build_generator.gd:653` (`created_by != "cast"`) & `assets/data/world_history.json` | Cast elders skipped by `npc_roll_way()` and `0` cast ways authored | Either author signature flagship Ways on key `R2–R4` cast elders in `world_history.json` (`cast_builds.gd`), OR allow deterministic `DaoWay.npc_roll_way()` on cast `R2+` NPCs when no authored Way is specified (then refresh `cast_ratings.json`). |
| **P2** | **R4 `cast_ratings.json` near-ceiling headroom (`+734` Elo)** on `thoi_khinh_hong` (`108,949.9` vs R4 ladder ceiling `109,683.6`); plus `R2` `luc_thanh_sam` (`65,013`) & `R3` `cu_thuy_bach` (`85,200`) near next-realm anchors | `assets/data/combat_rankings.json` (`ladders[4]` `k_max` range) | `ladders[4]` max `109,683.6` (`+734` above `thoi_khinh_hong`) | Widen R4 calibration ladder top rungs (`k_max` or top-rung headroom by `+10k–15k` Elo) next time `export_rankings_calibration.py` runs so capped Hóa Thần elders/players with Ways or artifacts do not clip the ladder ceiling. |
| **P2** | **`HerbFit` slows `FE→CF` `Kim Tủy Quả` to `~75y` (`1` pill attempt) & stalls `tong_mon` alchemy in `autoplay.gd`** | `tools/balance/autoplay.gd` (home relocation / M1–M3 action policy) & `assets/data/items_herbs.json` (`kim_tuy_qua` `fit` sensitivity) | `0/3` R1 lives got `>1` `ngung_nguyen_dan` brew; `2/3` `tong_mon` lives logged `0` crafts | Verify whether `HerbFit` slowdown on `kim_tuy_qua` (`min_age = 42`) is intended player relocation pressure; update `autoplay.gd` to relocate/rent at a compatible `HerbFit` town and exercise M1/M3 sinks (talismans, beasts, auctions, The Way). |
| **P2** | **Legacy M1 `economy_rules_test.gd:99-107` coupling & `npc_cohort.gd` post-compaction `mean_p` display** | `tests/unit/economy/economy_rules_test.gd:99-107` (`inv_frac`, `reserve_mult`) & `tools/balance/npc_cohort.gd:113` | Live `economy.json` pinned at `inv_frac = 0.5, reserve_mult = 4`; `npc_cohort` reads compacted dead stubs for `mean_p` | Decouple `economy_rules_test.gd` with an inline config fixture to unlock M1 Candidate #9 (`inv_frac = 0.6, reserve_mult = 8`, lifting `AC-RE-59` to `12.7–23.0%` at Year 100); snapshot `npc_cohort` `mean_p` before death compaction. |
| **P2** | **Watch items (no immediate edit needed):** `thoi` open Way bundles 4 progression stats (`7.2%` cult speed, `45%` herb growth, `21.7%` lifespan, `16%` pill effect); `T4 artifact` Great-Seat clearing is `11.5%` (`9/78`, offset by `T4 storage` `81.2%`); `S4b_beasts` wild refill remains a reserved stub | `assets/data/dao.json` (`thoi`), `src/gameplay/economy/market_auctions.gd:3065`, `src/gameplay/world/world_ticker.gd:844` | All within current GDD gates | Monitor `thoi` pick-rate & `T4 artifact` clearing once `autoplay.gd` integrates The Way and after `_HOUSE_CATS` & `R3/R4` census tuning lands. |

---

## 7. Verification & Clean-Repo Confirmation

- **Files created/modified in repository:** **1 file only** — `production/qa/evidence/balance/post-m3-balance-check-2026-12-02.md`.
- **Zero edits** to `src/`, `assets/data/`, `design/`, `tests/`, or `production/todo.md`.
- **Zero temporary scratch scripts** written inside the repository (all probe outputs and parsers ran in the external agent scratch folder).
- **Zero git commits** created.

---

## 8. Post-Tuning Verification (2026-12-02, P1-1..P1-4)

> **Scope**: 3-seed (`101`, `202`, `303`) 200-season (50-year) re-verification at `5,000` cultivators (`--years 50 --burn-in-years 10 --solvency-years 50 --ratings off`) on `C:\Users\xphuo\IdeaProjects\my-game` (`main` working tree with P1-1..P1-4 applied and rebuilt native `world_core` DLL supporting per-realm `stage_chance_by_realm`).
> **Runtime**: `world_sim.gd` built 5,000 cultivators in `4.2–4.4 s` and ticked 200 seasons at `103.4–109.6 ms/season` (plus matched 3-seed read-only diagnostic probe for stage distributions, per-band ceiling streaks, and Day-0/Year-50 Way population).

### 8.1 BEFORE vs AFTER Summary Table (All 4 P1 Changes)

| Change / Metric | Gate / Target | BEFORE (3 Seeds `101/202/303`) | AFTER (3 Seeds `101/202/303`) | Status |
|---|---|---|---|---|
| **P1-1: Great-Seat T2–T3 `>=2` clearing** | **`>= 50%`** | `39.6% / 37.6% / 40.5%` (agg **`39.2%`**, `571/1,455`) | **`50.2% / 52.1% / 52.9%`** (agg **`51.7%`**, `699/1,351`, **`+12.5 pp`**) | **PASS (3/3)** |
| **P1-1: Core 5 T2–T3 `>=2` clearing & share** | `>= 50%` | `64.4%` (`492/764`, `52.5%` share) | **`63.2%`** (`657/1,040`, **`77.0%`** share; Niche 4 `22.8%`) | **PASS** |
| **P1-1: Great-Seat T4 `>=1` clearing** | **`>= 25%`** | `48.9% / 39.1% / 41.2%` (agg `43.0%`, `61/142`) | **`36.0% / 31.4% / 32.4%`** (agg **`33.3%`**, `82/246`; T4 art `26.6%` vs prior `11.5%`) | **PASS (3/3)** |
| **P1-1: Fair-reserve mean hammer (`V_app`)** | `0.95–1.25×` | `1.151–1.161×` (T2–3 `1.161×`, T4 `1.100×`) | **`1.156–1.161×`** (T2–3 `1.175×`, T4 `0.985×`) | **PASS** |
| **P1-2: Year-50 living realm census** *(vs `[3936, 844, 191, 27, 3]`)* | Steady pyramid | Mean `[3503, 1189, 262, 42, 5]` (`R1 +41%`, `R2 +37%`, `R3 +54%`, `R4 +67%`) | Mean **`[3485, 1202, 266, 41, 6]`** (`R0 -11.5%`, **`R1 +42.5%`**, **`R2 +39.1%`**, **`R3 +51.9%`**, **`R4 +100%`**) | **NO RELIEF** |
| **P1-2: Year-50 Stage-3 (`ĐVM`) share** | Break `96–100%` monoculture | `R0 89.7%`, `R1 96.2%`, `R2 99.2%`, **`R3 100.0%`**, **`R4 100.0%`** | `R0 87.4–87.7%`, `R1 89.3–91.2%`, **`R2 82.1–84.4%`**, **`R3 65.2–73.7%`**, **`R4 33.3–60.0%`** | **PARTIAL PASS** |
| **P1-3: `special` world mean (Y50) & `special1`** | `0.90–1.15` / `< 2.5` | `special 2.12–2.17`; `special1` Y50 `2.48–2.59` | **`special 1.86–2.10`** (`-7.5%`); `special1` 200s mean **`2.26–2.28`** (world-mean pinned **`3.5–10.0%`**, any-mkt `98.5%`) | **IMPROVED** |
| **P1-3: High-tier bands (`pill4`, `pill5`, `artifact6`)** | Unpin from `p_max` | `ceiling_streak = 197/200`; `pill5 2.50`, `pill4 2.25`, `art6 1.92–2.20` | **`ceiling_streak = 197/200`** (`pill5 2.474`, `pill4 2.23–2.31`, `art6 2.01–2.17` all pinned **`196/200 = 98.0%`**) | **STILL PINNED** |
| **P1-3: World means (`pill`, `artifact`, `ore`)** | `0.90–1.15` | `pill 1.56–1.67`, `artifact 1.40–1.54`, `ore 1.32–1.36` | `pill 1.63–1.72`, `artifact 1.42–1.57`, `ore 1.35–1.38` | **WATCH** |
| **Macro: `AC-RE-37` post-BI annual `ΔM/M`** | `[-2%, +5%]` (`0` viol) | `[-1.52%, +4.72%]` (**`0`** viol across 3 seeds) | **`[-2.72%, +5.07%]`** (**`1 / 3 / 2` viol** = `6/120` yrs; D5 growth `+0.06%..+0.52%/yr`) | **REGRESSED (WATCH)** |
| **Macro: `MoneyLedger` `\|gap\|_max` & `AC-RE-39` pools** | `< 1e-6`, `>= 2.0s` | `3.35–4.54e-7`; pool `2.42–2.46s` (`0 <2s`) | **`3.64–3.91e-7`**; pool **`2.42–2.46s`** (war `2.46–2.48s`, **`0 <2s`**) | **PASS** |
| **Macro: Great Sect solvency, `Tr%`, hoard, Pawn** | `7/7` thriving, `0` breach | `7/7` thriving; `Tr 11.1–16.0%`; hoard `<= 0.734` (`0`); Pawn `25.0%` (`0`) | **`7/7` thriving** (`37.6–148.8k LT`); `Tr 12.3–17.2%`; hoard **`<= 0.739` (`0`)**; Pawn `25.0%` (`0`) | **PASS** |
| **P1-4: Day-1 authored cast `R2–R4` Ways** | `~50%`, seed-stable | **`0 / 202` (`0.0%`)** (`0/173` R2, `0/27` R3, `0/2` R4) | **`103 / 202` (`51.0%`)** on **3/3 seeds** (`91/173` R2, `10/27` R3, `2/2` R4; `113–117/221` total) | **PASS** |
| **P1-4: Year-50 living `R2–R4` Way population** | `~50%`, all 12 Ways | Cast/proc inversion at Y0→Y10 | **`157–167 / 308–316` (`50.0%–52.9%`)**; Cast `49.2–52.4%` vs Proc `53.3–58.5%`; **`12/12` Ways active** | **PASS** |

### 8.2 Detailed Findings by P1 Item

1. **P1-1 (`auction.house_category_weights`) — CLOSED (`PASS`):**
   - Weighted Great-Seat House lots (`{artifact:39, storage:16, diagram_manual:13, phu_bao:12, artifact_blueprint:7, insect_brood:5, talisman_pattern:5, beast_egg:3}`) lifted fair-reserve T2–T3 `>=2`-bidder clearing over the `50%` gate on **every seed** (`101: 50.2% [224/446]`, `202: 52.1% [234/449]`, `303: 52.9% [241/456]`; 3-seed aggregate **`51.7%`**, `>=1` clearing `61.7%`, mean hammer `1.175×`).
   - Category mix across `1,351` T2–T3 lots (`264` Great-Seat auctions): **Core 5** rose from `52.5% → 77.0%` (`artifact 28.4%` clearing `70.6% >=2`, `diagram_manual 13.5%` at `56.6%`, `pill 12.7%` at `100.0%`, `talisman 12.1%` at `22.0%`, `storage 10.3%` at `54.7%`); **Niche 4** dropped from `47.5% → 22.8%` (`artifact_blueprint 8.5%` at `20.9%`, `talisman_pattern 6.1%` at `2.4%`, `insect_brood 4.9%` at `24.2%`, `beast_egg 3.3%` at `0.0%`), plus `3` NPC-consigned `cong_phap` lots (`0.2%`).
   - T4 rare lots (`n = 246`, up from `142` because `1/3` of `artifact` draws roll T4) cleared **`33.3% >= 1`** (`31.4%–36.0%`, **PASS** `>= 25%`; T4 `artifact` jumped from `11.5% → 26.6%` [`50/188`], T4 `storage` `55.2%` [`32/58`], mean T4 hammer `0.985×`).

2. **P1-2 (`npc_cultivation_seasons_per_stage = [18, 28, 60, 120, 220]`) — PARTIAL (`Stage-3 monoculture broken; Year-50 census drift & mild AC-RE-37 dip remain`):**
   - **Stage pacing worked as designed on upper realms:** Decade-1 bottleneck stacking eased across every realm (`Y10` Stage-3 share: `R0 68.4–69.4%`, `R1 45.0–46.2%`, `R2 27.7–33.7%`, `R3 27.6–33.3%`, `R4 0.0–25.0%`), and Year-50 Stage distributions broke the `96%–100%` Stage-3 monoculture in `R2–R4` (Seed 101/202/303 Y50: `R0 [150–165, 140–150, 128–138, 3040–3058]` `87.4–87.7%`, `R1 [22–40, 30–39, 46–50, 1077–1096]` `89.3–91.2%`, `R2 [12–15, 8–17, 16–21, 216–228]` **`82.1–84.4%`**, `R3 [2–5, 5–7, 3–6, 26–30]` **`65.2–73.7%`**, `R4 [0–2, 0–1, 1–2, 2–3]` **`33.3–60.0%`**).
   - **Year-50 living realm census did NOT converge toward `canh-gioi.md` C2 targets:** `Y10` R3 eased slightly (`29–31` vs prior `34–36`), but by `Y50` all 3 seeds ended at `101: [3485, 1199, 270, 39, 7]`, `202: [3490, 1202, 264, 38, 6]`, `303: [3480, 1206, 263, 46, 5]` (`R1 +42.1–42.9%`, `R2 +37.7–41.4%`, `R3 +40.7–70.4%`, `R4 +66.7–133.3%`). Why: `R0` (`18` seasons → `~11.2 yrs` for 3 stages at `1.20×` `econ_mult`) and `R1` (`28` → `~17.5 yrs`) still finish well inside `50` years and remain tiny fractions of `120y/200y` lifespans, so the full Year-0 cohort still reaches Stage 3 and rolls `bt_fate`, and steady-state `R1/R2/R3` populations are controlled by `p_step` × lifespan ratio rather than sub-20-year stage transit time.
   - **Side effect on `AC-RE-37`:** Keeping more `R1–R4` cultivators actively advancing in Stages `0–2` raised post-burn-in `burn_stone` by `+2.8–3.5k LT/s` (`85.5–90.1k LT/s` vs prior `82.8–86.7k LT/s`), pulling ending money supply lower (`M_200 = 3.81–4.76M` vs `4.41–4.98M`) and creating **`6/120` mild `AC-RE-37` boundary crossings** across the 3 seeds (`S101`: `1` viol at `+5.07%` in D2; `S202`: `3` viol down to `-2.72%` in D3/D5; `S303`: `2` viol down to `-2.20%` in D4/D5). Decade-5 annualized growth still equilibrated cleanly (`+0.52% / +0.29% / +0.06%/yr`), and `MoneyLedger |gap|_max <= 3.91e-7`, `AC-RE-39` pools `>= 2.42s`, `d_scale 0.68–1.90`, `AC-RE-59/60`, and `7/7` `thriving` Great Sects all passed cleanly.

3. **P1-3 (`demand.wmix.special = 0.20, ore = 0.80`) — PARTIAL (`special relieved; pill4/pill5/artifact6 still ceiling-pinned`):**
   - Trimming `wmix.special` (`0.30 → 0.20`) lowered Y50 world-mean `special` from `2.12–2.17 → 1.86–2.10` (`101: 1.978`, `202: 2.101`, `303: 1.864`) and brought 200-season world-mean `special1` down to **`2.258–2.281`** (world mean pinned only **`3.5%–10.0%`** of seasons, though individual deficit markets still hit `p >= 2.5` in `197/200` seasons, `55.3–55.7%` of market-seasons). `ore` rose slightly (`1.32–1.36 → 1.35–1.38`).
   - Because Year-50 `R3/R4` census did not decline, **high-tier crafted bands remained hard-pinned (`98.0%` of seasons, `max_streak = 196/200`)** across all 3 seeds: `pill5` (`mean 2.474`, Y50 `2.500`, `98.0%` mkt-seasons), `pill4` (`mean 2.228–2.314`, Y50 `2.244–2.427`, `75.6–82.9%` mkt-seasons), and `artifact6` (`mean 2.006–2.174`, Y50 `1.791–2.200`, `98.0%` mkt-seasons), keeping Y50 world means elevated (`pill 1.625–1.719`, `artifact 1.418–1.570`, `talisman 1.354–1.418`; `talisman4` `mean 1.821–1.840`, world-mean pinned `30.5–40.0%`). Tier-1 consumer bands stayed healthy (`pill1 0.994–1.044`, `herb1 0.927–0.943`, `beast1 0.802–0.822`; T1 pills `reg_max 3.24–3.47× <= 3.5×`).

4. **P1-4 (Day-1 Cast Elder Ways) — CLOSED (`PASS`):**
   - `103 / 202` (`51.0%`) living authored `R2–R4` cast elders (`91/173` R2, `10/27` R3, `2/2` R4) hold a Way at Year 0 with **exact 3-seed determinism** (`way_seed = "cast"`), lifting total Day-1 `R2–R4` Way holders to `113–117 / 221` (`51.1%–52.9%`) across **all `12/12` flagship Ways**.
   - At Year 50, total living `R2–R4` Way holders remain locked on `dao.md`'s `50%` target across all 3 seeds: `101: 167/316 (52.8%)`, `202: 163/308 (52.9%)`, `303: 157/314 (50.0%)`, with full cast/procedural parity (`49.2–52.4%` cast vs `53.3–58.5%` procedural) and **all `12/12` Ways active** (`kiem` 26–34, `nghich` 26–33, `am_duong` 19–20, `thoi` 17–19, `can_khon` 14–19, `hon` 14–17; element-gated `5–10` each; variant `loi` `1`).

### 8.3 Updated Overall Verdict: **`WATCH`** *(Upgraded from `NEEDS TUNING`)*

- **Closed (`HEALTHY`):** **P1-1 Great-Seat Auctions (`AC-MK-15 #4`)** (`3/3` seeds PASS `>= 50%` T2–T3 & `>= 25%` T4) and **P1-4 Cast Elder Ways** (`103/202` `51.0%` Day-1, `50.0–52.9%` Year-50, `12/12` Ways), alongside `MoneyLedger` (`<= 3.91e-7`), `AC-RE-39` pools (`>= 2.42s`), and `7/7` `thriving` Great Sects.
- **Remaining `WATCH` items for a targeted follow-up pass:**
  1. **P1-2 Year-50 `R1–R4` census drift (`+39%..+100%`) & `AC-RE-37` mild dips (`-2.72%..+5.07%`, `6/120` yrs):** Per-realm `N_stage` broke the `R3/R4` Stage-3 monoculture, but correcting the steady-state `R1–R4` pyramid requires aligning `canh-gioi.md` C2 targets vs actual `p_step` / mortality-rate equilibrium (or deeper `R0/R1` stage pacing + re-centering `burn_stone` so annual `ΔM/M` stays inside `[-2%, +5%]` with `0` violations).
  2. **P1-3 High-tier price ceilings (`pill4`, `pill5`, `artifact6` `98.0%` pinned; `ceiling_streak = 197/200`):** Structural R3/R4 demand still overwhelms high-tier crafted workshop output; unpinning `pill4/5` and `artifact6` needs either high-tier supply/workshop capacity relief (`crafted.v_lo` / `s_cap` / rarity-4+ resource sites) or upstream `R3/R4` census reduction.

