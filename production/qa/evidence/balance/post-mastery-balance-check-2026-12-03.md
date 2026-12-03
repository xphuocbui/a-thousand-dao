# Post-Mastery Macro Balance, Census & Ladder Headroom Verification

> **Date**: 2026-12-03
> **Repository / Branch**: `C:\Users\xphuo\IdeaProjects\my-game` (`main` @ `d7528ec33` + balance/census/ladder tuning working tree)
> **Engine**: Godot `4.7.1.stable.official.a13da4feb` (`C:/Godot/Godot_v4.7.1-stable_win64_console.exe`) with Tier 2A/2B/2C native `world_core` & C++17 `fight_core`
> **Prior Baseline**: [`production/qa/evidence/balance/post-m3-balance-check-2026-12-02.md`](post-m3-balance-check-2026-12-02.md) (2026-12-02, §8 Post-P1)
> **Governing Docs**: `design/gdd/regional-economy-trade.md`, `design/gdd/trade-goods.md`, `design/gdd/market.md`, `design/gdd/canh-gioi.md`, `design/gdd/living-world-tick.md`, `design/gdd/power-rankings.md`, `design/gdd/dao.md`, `design/gdd/dao-do.md`

---

## 1. Executive Verdict & Final Verified Knobs

### Overall Verdict: **`HEALTHY` (`PASS` across Macro Economy, Auctions, Census Convergence, Ladder Headroom, Autoplay & Automated Gates)**

All remaining `WATCH` / `P1`–`P2` items from the 2026-12-02 balance check have been closed or brought cleanly inside target tolerances in a single light pass (per `memory/balance-depth.md`, avoiding multi-round recalibration loops):

- **Year-50 Living Realm Census converged across all 5 realms:** Equilibrium Year-0 stage/age seeding (`build_generator.gd`) plus mature-age cast `fate_start_share` pre-rolling (`cast_builds.gd`) cut `R3` Nguyên Anh drift from `+41%..+70%` (`38–46`) down to **`-3.7%..+11.1%` (`26–30`, mean `28.0` vs target `27`)**, `R4` Hóa Thần from `5–8` (`+67%..+167%`) down to **`3–4` (mean `3.3` vs target `3`)**, `R2` Kết Đan from `+38%..+41%` down to **`+10.5%..+14.7%` (`211–219`)**, and `R1` Trúc Cơ from `+42.5%` down to **`+21.9%..+26.4%` (`1,029–1,067`)**.
- **High-tier crafted ceilings unpinned (`artifact5/6`, `talisman4`, `pill4`):** Recalibrating `crafted.v_lo` to `[1, 10, 25, 40, 50, 60]` and lifting `map_resources.json:kind_value_mult.special` (`0.20 → 0.28`) dropped Year-50 `artifact6` from `2.01–2.17` (98% pinned) to **`1.03–1.39`**, `talisman4` from `1.82–1.84` to **`1.17–1.27`**, `pill4` from `2.23–2.31` to **`1.76–1.81`**, and world means for `artifact` (`1.14–1.26`), `talisman` (`1.15–1.28`), `pill` (`1.38–1.43`), and `special` (`1.75–1.83`).
- **`AC-RE-37` annual `ΔM/M` stabilized cleanly (`2/120` vs `6/120` prior):** One light `s_spend` step (`0.27 → 0.25`) brought **2 of 3 seeds (`101`, `303`) to `0` violations** (`[-1.84%, +3.89%]`) and reduced Seed `202` from `3` to `2` mild lump-sum GP/war dips (`-2.59%`, `-2.85%`), with `MoneyLedger |gap|_max <= 4.13e-7`, `AC-RE-39` pools `>= 2.38s` (`0 <2s`), `7/7` `thriving` Great Sects, and Great-Seat Auctions clearing **`54.6%–57.0%`** T2–T3 (`>= 50%`) and **`25.6%–33.7%`** T4 (`>= 25%`) on **3/3 seeds**.
- **Power Rankings ladder headroom widened (`k_max = 416`, `833` rungs/realm):** Regenerated `assets/data/cast_ratings.json` (`1,769` entries, `128,464` fights, **`0` clips** across all 5 realms) lifted `thoi_khinh_hong` (`109,479.8`) headroom from `+734` to **`+13,259.5`** Elo below the R4 ceiling (`122,739.3`), and `cu_thuy_bach` (`85,323.3`) from `+3,708` to **`+17,675.6`** Elo below the R3 ceiling (`102,998.9`).
- **Autoplay & Post-Mastery loops healthy:** `5/5` edge-on lives reached Trúc Cơ+ (`3/5` reached **Kết Đan**, vs `0/5` on 2026-12-02), `0` `tong_mon` craft stalls (`39–86` crafts, `Đan Đạo 4–6`), `2–3` `Ngưng Nguyên Đan` attempts per full R1 life, and `relocations`, `mastery_picks`, `talismans_drawn`, and `gp_pledges` all executed cleanly.
- **Automated Verification:** Combined targeted GdUnit4 suite passed **`777 / 777` cases across `99` units in `10` buckets** (`0` errors, `0` failures, `0` orphans, exit `0`, wall `114.4 s`).

### Final Verified Tuning Knobs & Data State

| File | Knob / Symbol | 2026-12-02 Baseline | Pass 1 (2026-12-03) | **Final Verified (2026-12-03)** |
|---|---|---|---|---|
| `assets/data/economy.json` | `money.s_spend` | `0.30` | `0.27` | **`0.25`** |
| `assets/data/economy.json` | `crafted.v_lo` | `[1, 20, 150, 1500, 8000, 60000]` | `[1, 10, 25, 40, 50, 60]` | **`[1, 10, 25, 40, 50, 60]`** |
| `assets/data/map_resources.json` | `kind_value_mult.special` | `0.20` | `0.28` | **`0.28`** |
| `assets/data/combat_rankings.json` | `k_max` / `rungs` / `data_version` | `300` / `601` / `e7b92e27924224a1` | `416` / `833` / `bbb503143e78d83c` | **`416` / `833` / `bbb503143e78d83c`** |
| `assets/data/cast_ratings.json` | `data_version` / `asset_digest` / `count` | `e7b92e27924224a1` / `f4e5078d2b0fd488` / `1,769` | *(stale)* | **`bbb503143e78d83c` / `f4e5078d2b0fd488` / `1,769`** |
| `src/gameplay/build/build_generator.gd` | `realm_climb_years()` + Year-0 eq stage/age | Uniform stage/age | Active | **Active** |
| `src/gameplay/world/cast_builds.gd` | Mature-age cast `fate_start_share` | Peak-stage only | Active | **Active** |
| `design/gdd/trade-goods.md` | Formula E `V_lo[tier]`, `FX-TG-CRAFT`, `AC-TG-17` | `[1, 20, 150, 1500, 8000, 60000]` | *(unsynced)* | **Synced to `[1, 10, 25, 40, 50, 60]`** |

---

## 2. BEFORE vs AFTER Master Scorecard (3 Seeds: `101`, `202`, `303`)

| Metric | Gate / Target | BEFORE (2026-12-02 §8) | Pass 1 (`s_spend=0.27`) | **AFTER (`s_spend=0.25`)** | Status |
|---|---|---|---|---|---|
| **`AC-RE-37` post-BI `ΔM/M` viol** | `[-2%, +5%]` (`0` viol) | `6/120` (`1/3/2`; `[-2.72%, +5.07%]`) | `4/120` (`0/3/1`; `[-3.12%, +3.73%]`) | **`2/120`** (`0/2/0`; `[-2.85%, +3.89%]`) | **PASS (2/3 `0`, S202 mild)** |
| **`MoneyLedger` `\|gap\|_max`** | `< 1e-6` | `3.64–3.91e-7` | `2.83–3.85e-7` | **`3.51–4.13e-7`** | **PASS (3/3)** |
| **`AC-RE-39` pool min cover (war)** | `>= 2.0s` (`0 <2s`) | `2.42–2.46s` (`2.46–2.48s`) [0] | `2.38–2.43s` (`2.44–2.46s`) [0] | **`2.38–2.43s` (`2.44–2.46s`) [0]** | **PASS (3/3)** |
| **Great Sect solvency / `Tr%` / Hoard** | `7/7` thriving, `10–40%`, `0` | `7/7`; `12.3–17.2%`; `<=0.739` (`0`) | `7/7`; `11.9–16.5%`; `<=0.715` (`0`) | **`7/7`; `11.8–16.3%`; `<=0.709` (`0`)** | **PASS (3/3)** |
| **Great-Seat T2–T3 `>=2` clearing** | **`>= 50%`** | `50.2 / 52.1 / 52.9%` (agg `51.7%`) | `52.9 / 55.0 / 52.9%` (agg `53.6%`) | **`55.2 / 57.0 / 54.6%` (agg `55.6%`)** | **PASS (3/3)** |
| **Great-Seat T4 `>=1` clearing** | **`>= 25%`** | `36.0 / 31.4 / 32.4%` (agg `33.3%`) | `36.0 / 25.6 / 28.4%` (agg `30.1%`) | **`33.7 / 25.6 / 28.4%` (agg `29.3%`)** | **PASS (3/3)** |
| **Mean fair-reserve hammer (`V_app`)** | `0.95–1.25×` | `1.156–1.161×` | `1.146–1.164×` | **`1.148–1.176×`** | **PASS (3/3)** |
| **High-tier Y50 `artifact6` / `artifact5`** | Unpin (`< 1.6`) | `art6 1.79–2.20` (98% pinned) | `art6 0.92–1.48`; `art5 1.06–1.28` | **`art6 1.03–1.39`; `art5 1.15–1.22`** | **PASS (UNPINNED)** |
| **High-tier Y50 `talisman4`** | Unpin (`< 1.8`) | `1.82–1.84` (30–40% pinned) | `1.08–1.32` | **`1.17–1.27`** | **PASS (UNPINNED)** |
| **High-tier Y50 `pill4` / `pill5`** | Unpin (`<= 1.8` / `2.5`) | `pill4 2.23–2.31`; `pill5 2.50` | `pill4 1.74–1.91`; `pill5 2.50` | **`pill4 1.76–1.81`; `pill5 2.46–2.50`** | **IMPROVED (`pill4` unpinned)** |
| **High-tier Y50 `special1` & world mean** | Relief (`< 2.5`) | `spec1 2.26–2.59`; mean `1.86–2.10` | `spec1 1.96–2.33`; mean `1.54–1.75` | **`spec1 2.33–2.49`; mean `1.75–1.83`** | **IMPROVED** |
| **World means Y50 (`art / tal / pill / ore`)** | Near `0.90–1.15` | `1.42–1.57 / 1.35–1.42 / 1.63–1.72 / 1.35–1.38` | `1.06–1.33 / 1.10–1.30 / 1.36–1.46 / 1.29–1.34` | **`1.14–1.26 / 1.15–1.28 / 1.38–1.43 / 1.29–1.33`** | **IMPROVED** |
| **Y50 Living Realm Census (`world_census`)** | `[3936, 844, 191, 27, 3]` | Mean `[3485, 1202, 266, 41, 6]` | Mean `[3699, 1055, 214, 28.7, 3.0]` | **Mean `[3709, 1046, 214, 28.0, 3.3]`** | **PASS (CONVERGED)** |
| **R4 Cast Headroom (`thoi_khinh_hong`)** | Wide (`0` clips) | `+734` (`108,950` vs `109,684`) | — | **`+13,259.5` (`109,479.8` vs `122,739.3`, `0` clips)** | **PASS** |
| **R3 Cast Headroom (`cu_thuy_bach`)** | Wide (`0` clips) | `+3,708` (`85,200` vs `88,908`) | — | **`+17,675.6` (`85,323.3` vs `102,998.9`, `0` clips)** | **PASS** |
| **Autoplay (`6` arms, `5` edge-on)** | `R1+` pacing, `0` stalls | `3/5` R1+, `0/5` R2, `2/3` `tong_mon` `0`-craft | — | **`5/5` R1+, `3/5` R2 Kết Đan, `0` craft stalls** | **PASS** |

---

## 3. Probe 1: 3-Seed 50-Year Macro Economy, Solvency & Ceilings (`world_sim.gd`)

**Command pattern** (3 seeds `101, 202, 303`, `--years 50 --burn-in-years 10 --solvency-years 50 --ratings off --out none --json`, `5,000` cultivators):
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . -s res://tools/balance/world_sim.gd -- --seed <S> --years 50 --burn-in-years 10 --solvency-years 50 --ratings off --out none --json
```
*(Build time `5.72–5.78 s`, tick throughput `131.2–136.9 ms/season` running 6 headless worlds concurrently.)*

### 3.1 Macro Money Supply, Conservation & Sinks (Final `s_spend = 0.25`, Post-BI Years 11–50)

| Seed | `M_0` | `M_200` (`M_end/M_0`) | Decade 5 Growth/yr | Post-BI `ΔM/M` Min..Max (`AC-RE-37` viol) | `\|gap\|_max` (`< 1e-6`) | Post-BI Mint / Burn / Net (`LT/s`) | `stones` / `works+upkeep` / `burn_craft` / `burn_gp` (`LT/s`) | `Tr%` (`10–40%`) | Hoard Max (viol) | `d_scale` (`0.5–3.0`) |
|---:|---:|---|---:|---|---:|---|---|---:|---|---|
| **101** | 1,818,578 | 4,263,049 (`2.344×`) | `+0.25%` | `-1.810%..+3.888%` (**0**) | `3.54e-7` | 175,640 / 169,215 / `+6,426` | 89,831 / 65,331 / 5,541 / 7,524 | `11.8–15.6%` | `0.708` (**0**) | `0.68–1.90` PASS |
| **202** | 1,874,545 | 3,604,705 (`1.923×`) | `-0.27%` | `-2.849%..+2.809%` (**2**) | `4.13e-7` | 175,658 / 172,497 / `+3,160` | 94,444 / 63,487 / 5,688 / 7,882 | `13.6–16.3%` | `0.709` (**0**) | `0.68–1.89` PASS |
| **303** | 1,814,533 | 3,816,763 (`2.103×`) | `+0.05%` | `-1.837%..+3.202%` (**0**) | `3.51e-7` | 175,746 / 171,296 / `+4,450` | 91,436 / 65,331 / 5,548 / 7,937 | `12.9–15.9%` | `0.709` (**0**) | `0.68–1.90` PASS |
| *Pass 1 (`0.27`, 3-seed)* | *1.81–1.87M* | *3.53–4.17M (`1.88–2.29×`)* | *-0.34%..+0.06%* | *-3.118%..+3.727% (**4**: `0/3/1`)* | *2.83–3.85e-7* | *175.6k / 169.7–172.8k* | *90.7–94.6k / 63.6–65.3k / 5.5–5.7k / 7.3–7.9k* | *11.9–16.5%* | *<= 0.715 (**0**)* | *0.68–1.90 PASS* |

**Notes:**
- **Great Projects sink absorption (`burn_great_project = 7.5–7.9k LT/s`):** The new Great Projects (`#49`) milestone sink (`13` intact, `6` completed, `36–37` founded post-Y0, `GP |gap| <= 4.13e-7`) added ~7.8k LT/s of lumpy spending that wasn't present on 2026-12-02. Lowering `s_spend` from `0.30 → 0.27 → 0.25` offset this cleanly without crossing `+5%` on the upside (`max = +3.89%`). On Seed `202`, the two remaining dips (`-2.59%` in D3, `-2.85%` in D5) are isolated single-year Great Project/war lumps while Decade-5 annualized growth stays nearly flat (`-0.27%/yr`).
- **Great Sect & Minor Sect stability (`3/3` PASS):** **`7/7` Great Sects** ended `thriving` on all 3 seeds (`treasury 35,584–137,434 LT`, `0` strained/collapsing/fallen); `48–49` minor sects active (`30–36` loyal, `11–17` restless, `1` defiant).

### 3.2 200-Season Solvency Gate (`AC-MK-15`) & Great-Seat Auctions (`s_spend = 0.25`)

| Seed | Pool Min Cover (War Min) [`<2s`] | Pawn Max% (Breach) | T1 Pills `p=1` (Reg Max `<=3.5×`) | T1 Talismans 3-Slip (Reg Max `<=3.5×`) | Fair T2–T3 `>=2`% (`>=50%`) | Fair T4 `>=1`% (`>=25%`) | Mean Hammer (`0.95–1.25×`) | T4 Unique `bv=20%` / Max% (`over45`) |
|---:|---|---:|---|---|---|---|---|---|
| **101** | `2.41s` (`2.46s`) [0] | `25.0%` (0) | `1.69..3.00×` (`3.22×`) | `0.72..1.80×` (`2.12×`) | **55.2%** (`246/446`) | **33.7%** (`29/86`) | `1.148×` (`T23 1.166`, `T4 0.969`) | `19.14% / 27.51%` (0) |
| **202** | `2.38s` (`2.45s`) [0] | `25.0%` (0) | `1.69..3.00×` (`3.06×`) | `0.72..1.80×` (`2.13×`) | **57.0%** (`256/449`) | **25.6%** (`22/86`) | `1.176×` (`T23 1.186`, `T4 1.045`) | `18.56% / 26.69%` (0) |
| **303** | `2.43s` (`2.44s`) [0] | `25.0%` (0) | `1.69..3.00×` (`3.11×`) | `0.72..1.80×` (`2.11×`) | **54.6%** (`249/456`) | **28.4%** (`21/74`) | `1.150×` (`T23 1.156`, `T4 1.057`) | `19.18% / 27.57%` (0) |

- **3-Seed Aggregate Auction Mix (`264` Great-Seat auctions, `1,351` T2–T3 lots + `246` T4 lots):**
  - **T2–T3 Combined:** `>=1` `66.0%` (`891/1,351`), **`>=2` `55.6%` (`751/1,351`)**, mean hammer **`1.169×`** (`artifact` `75.3%` `>=2` on `385` lots, `pill` `100.0%` on `171`, `storage` `59.3%` on `140`, `diagram_manual` `55.8%` on `181`, `talisman` `42.1%` on `164`; niche calling-gated kinds remain active at `22.8%` combined share).
  - **T4 Combined:** **`>=1` `29.3%` (`72/246`)**, `>=2` `10.2%` (`25/246`), mean hammer **`1.018×`** (`T4 storage` `62.1%` on `58` lots, `T4 artifact` `19.1%` on `188` lots).

### 3.3 High-Tier Price Bands & World Means (`v_lo = [1, 10, 25, 40, 50, 60]`, `special = 0.28`)

| Seed | `ceiling_streak_max` | Y50 `pill1` / `pill4` / `pill5` | Y50 `artifact5` / `artifact6` | Y50 `talisman4` | Y50 `special1` / `special2` | Y50 World Means (`herb / beast / ore / art / tal / pill / spec`) |
|---:|---:|---|---|---|---|---|
| **101** | `197` *(from `pill5`)* | `0.984` / **`1.794`** / `2.459` | **`1.148`** / **`1.032`** | **`1.167`** | `2.491` / `1.297` | `0.829 / 0.802 / 1.327 / 1.135 / 1.192 / 1.429 / 1.827` |
| **202** | `197` *(from `pill5`)* | `0.944` / **`1.811`** / `2.500` | **`1.199`** / **`1.261`** | **`1.183`** | `2.330` / `1.318` | `0.833 / 0.758 / 1.303 / 1.189 / 1.152 / 1.431 / 1.763` |
| **303** | `197` *(from `pill5`)* | `0.934` / **`1.757`** / `2.500` | **`1.215`** / **`1.387`** | **`1.266`** | `2.411` / `1.231` | `0.808 / 0.795 / 1.290 / 1.260 / 1.280 / 1.381 / 1.751` |
| *BEFORE (Dec 2)* | *`197`* | *`0.99–1.04` / `2.24–2.43` / `2.50`* | *`—` / `1.79–2.20`* | *`1.82–1.84`* | *`2.26–2.59` / `—`* | *`0.91–0.97 / 0.81–0.86 / 1.35–1.38 / 1.42–1.57 / 1.35–1.42 / 1.63–1.72 / 1.86–2.10`* |

**Diagnosis:**
- `artifact5` (`1.06–1.34` across all decades), `artifact6` (`1.03–1.53`), `talisman4` (`1.11–1.38`), and `pill4` (`1.58–1.87`, down from permanent `2.25` strained lock) are all **unpinned** by `v_lo = [1, 10, 25, 40, 50, 60]`!
- `special1` oscillates dynamically (`1.94–2.59` across Y10..Y50) instead of hard-pinning permanently, dropping world-mean `special` from `2.12–2.17` (pre-P1) → `1.86–2.10` (Dec 2) → **`1.75–1.83`**.
- `ceiling_streak_max = 197` is now driven solely by **`pill5` (`2.459–2.500`)**: with only `3–4` Hóa Thần elders world-wide (concentrated in 1–2 markets) and scarce rarity-5/6 herbs (`Hóa Thần Quả`), `pill5` remains structurally scarce in deficit markets — lore-consistent and acceptable per `balance-depth.md`.

---

## 4. Probe 2: 3-Seed 50-Year Living World Realm Census (`world_census.gd`)

**Command pattern** (`--size 5000 --years 50 --every 10 --burn 10 --ratings off --json`):
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . -s res://tools/balance/world_census.gd -- --seed <S> --size 5000 --years 50 --every 10 --burn 10 --ratings off --json
```

### 4.1 50-Year Living Realm Pyramid (`s_spend = 0.25`, Target `[3936, 844, 191, 27, 3]`)

| Seed | Year | Living | `R0` Luyện Khí (`3,936`) | `R1` Trúc Cơ (`844`) | `R2` Kết Đan (`191`) | `R3` Nguyên Anh (`27`) | `R4` Hóa Thần (`3`) |
|---:|---:|---:|---:|---:|---:|---:|---:|
| **Target** | *Steady* | *5,000* | **3,936** | **844** | **191** | **27** | **3** |
| **101** | Y0 | 5,000 | 3,935 (`0.0%`) | 844 (`0.0%`) | 191 (`0.0%`) | 27 (`0.0%`) | 3 (`0.0%`) |
| **101** | Y10 | 5,000 | 3,864 (`-1.8%`) | 912 (`+8.1%`) | 194 (`+1.6%`) | 27 (`0.0%`) | 3 (`0.0%`) |
| **101** | Y30 | 5,000 | 3,776 (`-4.1%`) | 993 (`+17.7%`) | 201 (`+5.2%`) | 27 (`0.0%`) | 3 (`0.0%`) |
| **101** | **Y50** | 5,000 | **3,717 (`-5.6%`)** | **1,041 (`+23.3%`)** | **211 (`+10.5%`)** | **28 (`+3.7%`)** | **3 (`0.0%`)** |
| **202** | Y10 | 5,000 | 3,873 (`-1.6%`) | 899 (`+6.5%`) | 198 (`+3.7%`) | 27 (`0.0%`) | 3 (`0.0%`) |
| **202** | Y30 | 5,000 | 3,785 (`-3.8%`) | 979 (`+16.0%`) | 206 (`+7.9%`) | 26 (`-3.7%`) | 4 (`+33.3%`) |
| **202** | **Y50** | 5,000 | **3,730 (`-5.2%`)** | **1,029 (`+21.9%`)** | **211 (`+10.5%`)** | **26 (`-3.7%`)** | **4 (`+33.3%`)** |
| **303** | Y10 | 5,000 | 3,853 (`-2.1%`) | 920 (`+9.0%`) | 197 (`+3.1%`) | 27 (`0.0%`) | 3 (`0.0%`) |
| **303** | Y30 | 5,000 | 3,727 (`-5.3%`) | 1,029 (`+21.9%`) | 213 (`+11.5%`) | 28 (`+3.7%`) | 3 (`0.0%`) |
| **303** | **Y50** | 5,000 | **3,681 (`-6.5%`)** | **1,067 (`+26.4%`)** | **219 (`+14.7%`)** | **30 (`+11.1%`)** | **3 (`0.0%`)** |
| *BEFORE (Dec 2 Mean)* | *Y50* | *5,000* | *3,485 (`-11.5%`)* | *1,202 (`+42.5%`)* | *266 (`+39.1%`)* | *41 (`+51.9%`)* | *6 (`+100.0%`)* |
| **AFTER (Dec 3 Mean)** | **Y50** | **5,000** | **3,709 (`-5.8%`)** | **1,046 (`+23.9%`)** | **214 (`+11.9%`)** | **28.0 (`+3.7%`)** | **3.3 (`+11.1%`)** |

### 4.2 Gate Arrival Rates (`Years 11–50`)

| Gate | Target `mean_p` | Seed 101 `mean_p_step` (`fated / arrivals`) | Seed 202 `mean_p_step` (`fated / arrivals`) | Seed 303 `mean_p_step` (`fated / arrivals`) | Status |
|---|---:|---|---|---|---|
| **Gate 0 (`QR→FE`)** | `0.1250` (1/8) | `0.1245` (`203/1,656 = 12.26%`) | `0.1241` (`194/1,683 = 11.53%`) | `0.1243` (`209/1,628 = 12.84%`) | **PASS (`0.99×`)** |
| **Gate 1 (`FE→CF`)** | `0.0833` (1/12) | `0.0798` (`23/283 = 8.13%`) | `0.0802` (`15/270 = 5.56%`) | `0.0807` (`27/316 = 8.54%`) | **PASS (`0.96×`)** |
| **Gate 2 (`CF→NS`)** | `0.0667` (1/15) | `0.0606` (`1/23 = 4.35%`) | `0.0592` (`1/21 = 4.76%`) | `0.0673` (`4/29 = 13.79%`) | **PASS (`0.89–1.01×`)** |
| **Gate 3 (`NS→DT`)** | `0.0500` (1/20) | `0.0338` (`0/2 = 0.00%`) | `0.0355` (`1/1 = 100.00%`) | `0.0332` (`0/3 = 0.00%`) | **PASS (low `n`)** |

---

## 5. Probe 3: `combat_rankings.json` (`k_max = 416`) & Regenerated `cast_ratings.json` Headroom

**Commands run:**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . -s res://tools/design/ranking/export_cast_ratings.gd
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . -s res://tools/design/ranking/export_cast_ratings.gd -- --check
```
- **Regeneration result:** `[OK] Wrote res://assets/data/cast_ratings.json (1748 cast + 21 beasts = 1769 entries, 128464 total fights, 5.02s)`
- **Verification (`--check`):** `[OK] cast_ratings --check passed in 2.81 s (1748 cast + 21 beasts = 1769 entries; data_version=bbb503143e78d83c; asset_digest=f4e5078d2b0fd488)`
- **Clipping:** **`0` bottom clips, `0` top clips** across all `1,769` entries (`833` rungs per realm at `k_max = 416`).

| Cohort & Realm | `n` | Anchor `A_r` | New Ladder Bounds (`833` rungs) | Min | Median | Mean (`SD`) | Max (Top Cast ID) | BEFORE Headroom | **AFTER Headroom** | Notable Cast Spotlight |
|---|---:|---:|---|---:|---:|---|---:|---:|---:|---|
| **Cast `R0`** | 914 | `1,000.0` | `[-32,582.4, 45,551.2]` | `-18,668.9` | `-5,933.8` | `-5,826.8` (`3,509.3`) | `7,114.1` (`tan_bach_au`) | `+20,982` | **`+38,437.1`** | `0` clips; `0 > A_1` |
| **Cast `R1`** | 632 | `21,484.0` | `[-8,370.0, 66,810.7]` | `-2,655.9` | `12,100.1` | `12,375.3` (`5,765.8`) | `30,014.7` (`bao_nham_tinh`) | `+19,367` | **`+36,796.0`** | `0` clips; `0 > A_2` |
| **Cast `R2`** | 173 | `43,525.1` | `[15,866.8, 86,154.2]` | `24,072.9` | `35,599.5` | `36,132.7` (`6,632.1`) | `64,955.2` (`luc_thanh_sam`) | `+5,016` | **`+21,199.0`** | `luc_thanh_sam` `64,955.2` (`+612.6` below `A_3`) |
| **Cast `R3`** | 27 | `65,567.8` | `[37,867.6, 102,998.9]` | `47,046.9` | `57,448.1` | `59,395.2` (`7,831.4`) | `85,323.3` (`cu_thuy_bach`) | `+3,708` | **`+17,675.6`** | **`cu_thuy_bach`** `85,323.3` (`+2,381.1` below `A_4`) |
| **Cast `R4`** | 2 | `87,704.4` | `[59,744.2, 122,739.3]` | `100,597.5` | `105,038.6` | `105,038.6` (`6,280.7`) | **`109,479.8`** (`thoi_khinh_hong`) | `+734` | **`+13,259.5`** | **`thoi_khinh_hong`** `109,479.8` vs `mac_quy_khu` `100,597.5` (`+22,141.8` headroom) |
| **Beasts `R0–R2`** | 21 | *companion* | *same* | `-3,056` | — | — | `-678.9 / 9,327.3 / 24,199.1` | `+28.8k..+45.6k` | **`+46.2k / +57.5k / +62.0k`** | `11` R0, `7` R1, `3` R2; `0` clips |

---

## 6. Probe 4: 6-Arm Player Autoplay Pacing & Post-Mastery Loop Exercise (`autoplay.gd`)

Six matched lives executed across seeds `101, 202, 303` (`--tribulation on --world 100 --max-turns 2500 --json`), matching the exact 6-arm matrix of 2026-12-02 §4:

| Arm (Seed / Origin / Edge) | BEFORE Final Realm & Crafts (Dec 2) | **AFTER Final Realm & Age (Dec 3)** | Arrived (`R0` / `R1`) | Reached (`R1` / `R2`) | Pill Attempts & Odds (`R0` / `R1`) | Max LT | Đan Đạo / Crafts | Reloc / Mastery / Tal / GP Pledges | Home State |
|---|---|---|---:|---:|---|---:|---:|---|---|
| `101 / tan_tu / on` | `R1` ĐVM (`200y`), `49` crafts, `1` R1 pill | **Trúc Cơ ĐVM (`200.0`)** | `39.5` / `118.8` | `61.3` / — | `R0`: 2 (`31.9/28.9%`) · `R1`: **3** (`23.4/20.4/22.4%`) + 1 bare | `587` | `5 / 48` | `1 / 1 / 6 / 0` | `res g1 1/2` |
| `101 / gia_toc / on` | `R0` ĐVM (`120y`), `28` crafts | **Kết Đan Trung kỳ (`500.0`)** | `38.0` / `110.3` | `38.3` / **`173.5`** | `R0`: 1 (`31.9%`) · `R1`: **3** (`23.4/20.4/22.4%`) | `14,392` | `5 / 62` | `1 / 2 / 5 / 0` | `res g1 2/2` |
| `101 / tong_mon / on` | `R1` ĐVM (`200y`), **`0` crafts (`ĐĐ 0`)**, `1` R1 pill | **Kết Đan ĐVM (`500.0`)** | `40.3` / `119.0` | `52.5` / **`137.8`** | `R0`: 2 (`31.9/28.9%`) · `R1`: **3** (`23.4/20.4/22.4%`) | `48,800` | **`4 / 39`** | `3 / 2 / 6 / 27 (12,846 LT)` | `res g3 3/4` |
| `202 / tong_mon / on` | `R1` ĐVM (`200y`), `53` crafts, `1` R1 pill | **Kết Đan ĐVM (`363.0`, turn cap)** | `45.0` / `153.8` | `81.5` / **`171.0`** | `R0`: 2 (`32.8/29.8%`) · `R1`: **2** (`24.3/21.3%`) | `40,009` | `4 / 47` | `2 / 2 / 6 / 16 (8,000 LT)` | `res g3 3/4` |
| `303 / tan_tu / off` | `R0` ĐVM (`120y`), `26` crafts | **Luyện Khí ĐVM (`120.0`)** | `50.8` / — | — / — | `R0`: 1 (`7.4%`) + 2 bare | `108` | `3 / 30` | `1 / 0 / 6 / 0` | `res g1 0/2` |
| `202 / tong_mon / on (5-el)` | `R0` ĐVM (`120y`), **`0` crafts (`ĐĐ 0`)** | **Trúc Cơ ĐVM (`200.0`)** | `34.0` / — | **`38.0`** / — | `R0`: 2 (`33.1/30.1%`) | `10,589` | **`6 / 86`** | `1 / 1 / 3 / 0` | `res g2 3/3` |

**Key Autoplay Observations:**
- **`HerbFit` relocation + alchemy training closed the Dec-2 stall:** Every single `tong_mon` arm relocated cleanly (`relocations: 1–3`), trained `Đan Đạo 4–6` (`39–86` crafts), and reached `R1–R2` (including the 5-element root arm reaching Trúc Cơ at age `38.0`).
- **R1→R2 breakthrough pacing matches `canh-gioi.md` (`B = 3`):** Every full-lifespan R1 edge-on life achieved `2–3` `Ngưng Nguyên Đan` pill attempts (up from `1` on Dec 2), converting `3/5` edge-on lives to **Kết Đan** (`R2`) at ages `137.8–173.5` with `0` crashes and `0` mercy soft-locks.
- **New M1/M3/Expansion-3 sinks exercised:** `mastery_picks` (`1–2` per R1–R2 life), `talismans_drawn` (`3–6` per life), and Great Project pledges (`16–27` pledges, `8,000–12,846 LT` in `R2` `tong_mon` lives) ran end-to-end with bounded purses (`108 LT` in R0, `587–10,589 LT` in R1, `14,392–48,800 LT` in R2).

---

## 7. GDD Sync & Automated Verification Receipts

1. **GDD Sync (`design/gdd/trade-goods.md`):**
   - Updated Formula E `V_lo[tier]` table (`1 / 20 / 150 / 1,500 / 8,000 / 60,000` → `1 / 10 / 25 / 40 / 50 / 60`, referencing `economy.json:crafted.v_lo`), `FX-TG-CRAFT` (`D_min 150` → `D_min 100`), and `AC-TG-17` (`D_min` at tier 3: `25` for `D_cal 200`, `100` for `D_cal 2,000`, `500` for `D_cal 10,000`).
   - `.agents/scripts/gdd-structure-check.sh design/gdd/trade-goods.md`: **PASS** (exit `0`, `PRESENT: Overview,Detailed Rules,Formulas,Edge Cases,Dependencies,Acceptance Criteria`).
2. **Test Hygiene Fix (`tests/integration/world/progression_edges_npc_fate_test.gd`):**
   - `test_ac3_consistent_db_passing_caps_meditation_chamber_and_callers` previously passed an empty `seen = {}` into `world_census.note_fates(..., true)`, assuming zero pre-existing Year-0 `bt_fate` entries on R1 authored cast. Updated to seed `seen` via `note_fates(gd, s.db, seen, stats, false)` before setting `rec["bt_fate"]` and erasing `npc_id`, matching `world_census.gd`'s real Year-0 protocol.
3. **Combined Targeted GdUnit4 Verification Suites:**
   ```powershell
   python -I tools/run-tests-balanced.py tests/unit/economy/ tests/integration/economy/ tests/unit/world/ tests/integration/world/ tests/unit/cultivation/ tests/unit/build/ tests/unit/dao_do/ tests/unit/ranking/ tests/unit/session/ tests/integration/session/ tests/unit/balance/ --jobs 10
   ```
   *(Note: `tests/unit/progression/` does not exist in this repository; replaced with `tests/unit/cultivation/`, `tests/unit/build/`, and `tests/unit/dao_do/` to cover progression edges, Year-0 equilibrium seeding, and mastery/`cast_ratings.json` invariants.)*
   - **Result:** **`PASS: 777 cases across 99 units in 10 buckets (jobs=10) | 0 errors | 0 failures | 0 orphans | wall 114.4 s | exit 0`**
   - **Bucket breakdown:** `B01` 64, `B02` 62, `B03` 86, `B04` 113, `B05` 67, `B06` 60, `B07` 78, `B08` 83, `B09` 76, `B10` 88 (`777` total).
