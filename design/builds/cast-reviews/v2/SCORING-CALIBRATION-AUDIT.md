# v2 Build Scoring Calibration Audit & Devil's Advocate Report — *Ten Thousand Daos*

> **Status:** FINAL PASS COMPLETE — **100% Audit across All `34/34` Waves (`502/502` Handcrafted Builds / `2,510` Unanchored Advisor Reviews across Squads 1–6)**  
> **Author:** `@scoring-critic` (Cross-Squad Calibration Auditor & Devil's Advocate for the Scoring Redesign)  
> **Ground-Truth Sources:** [`compiled_reviews.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/compiled_reviews.json), [`all_packets_data.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/packets/all_packets_data.json), [`RANKING.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/RANKING.md), [`UX-READABILITY-AUDIT.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/UX-READABILITY-AUDIT.md), [`LIVE-BUG-AND-LINTER-LEDGER.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/LIVE-BUG-AND-LINTER-LEDGER.md), [`assign_build_levels.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/assign_build_levels.py), and [`character-build-levels.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/character-build-levels.md).  
> **Ready For:** **9-Chair Scoring-System Redesign Roundtable** (`5` Advisors + `@ux-clarity-vet` + `@systems-synthesizer` + `@scoring-critic` + `@compiler-v2`).

---

## Executive Summary — Six Final `n = 502` Bombshells

Every figure below was computed directly via `python -I` across **all `502` handcrafted builds** (`w01–w34`, `2,510` reviews across Squads 1–6: `S1–S5 = 90` builds each, `S6 = 52`). With 100% of the cast compiled, the empirical case for retiring the Pass 2 checklist and rebuilding around a **decoupled multi-axis architecture** is airtight:

1. **Old `build_level` (`0–10`) Explains Only `4.0%` of Build Quality (`r = +0.199, ρ = +0.207`)—and Places `100%` of S-Tier Builds (`14/14`) Below Broken `BL 8–9` Builds:**
   - Across all `502` builds, `BL 6` (`6.59`) beats `BL 7` (`6.36`), `BL 5` (`6.36`) ties `BL 7`, and `BL 8` (`7.22`) beats `BL 9` (`7.02`).
   - **ALL FOURTEEN (`14/14`) Grade S builds (`comp >= 8.8`, `#001–#014`) sit at `BL 4–7`**—including **FOUR `BL 4` S-tiers** (`#003 cung_mac_suong` `9.30`, `#008 luc_thuong_lam` `9.10`, `#011 bao_te_hai` `9.00`, `#012 vu_ngo_dong` `9.00`) jailed solely by `lv5_multi_tech`, and **`#006 ngu_lam_son` (`9.20` S-tier, Global #14 Patriarch) branded `BL 5 / mimic = trap`**! Every single S-tier sits below `BL 8` `tham_trung_binh` (`5.20`) and `BL 9` `thang_vo_ta` (`4.10`).
2. **Old `mimic_rating` (`r = +0.353, ρ = +0.365`; non-`trap` `ρ = +0.225`) Fails in BOTH Directions:**
   - Small-denominator `coherence < 65%` falsely branded **6 S/A builds** (`ngu_lam_son` `9.20`, `thieu_thanh_dai` `8.60`, `lam_da_hac` `8.30`, `quyen_thanh_lam` `8.20`, `nhac_chinh_hanh` `8.20`, `muc_tan_vu` `7.90`) as **`trap`**, pushing `mimic = trap` (`n = 70`) to `4.95` (SD `1.71`, range `1.9–9.2`).
   - Meanwhile, **`304` `partial` builds** span `2.2` to `9.5`—bundling `54` S/A builds (`#002 ham_tan_chung` `9.50`, `#003 cung_mac_suong` `9.30`, `#050 chuc_du_am` `8.30`) alongside catastrophic `0`-damage / `0`-beast / `0-c_art` / sub-second-drought bricks (`gia_chi_lo` `2.20`, `kim_tich_phuc` `2.40`, `giai_van_tieu` `3.30`, `doi_huyen_nghien` `3.90`, `doi_kim_truc` `5.20`, `tien_kho_dang` `5.30`, `van_nhan_huong` `6.10`).
3. **The Final `n = 502` Art-Count Curve Is an Inverted-U ("Goldilocks Zone" at `3–7` Arts)—Explaining Why Raw `arts_count` Linear Correlation Was `r = +0.014`:**
   - Adding `140` `BL 4` builds (`w25–w34`) revealed **both** tails: `1–2` arts (`n = 61`, mean **`5.45`**, `41.0%` D) suffers from half-wired skeletons (`kim_tich_phuc`, `gia_chi_lo`), `8–9` arts (`5.93`, `35.3%` D) and `10+` arts (`5.60`, `38.7%` D, highest `BL 7.42`!) suffer from bloat—while **`3–5` arts (`n = 219`, `6.56`, `8` S-tiers, `14.6%` D)** and **`6–7` arts (`n = 140`, `6.61`, `6` S-tiers, `17.1%` D)** hold **`14/14` (`100%`) of all S-tier builds**!
4. **Full 6-Squad OLS Calibration (`n = 502, R² = 0.628`) Separates Real `w32–w34` Quality Drops from Squad 3–4 Upward Drift:**
   - **Squad 1 (`w01–w06`):** Reference baseline, **ceiling-compressed (`0` S-tiers, `max 8.70`)**.
   - **Squad 2 (`w07–w12`):** Mild overall (`+0.13`, n.s.), `+0.43 (t=+2.4)` in Kết Đan (`5` S-tiers).
   - **Squad 3 (`w13–w18`) & Squad 4 (`w19–w24`):** Statistically significant upward OLS drift (**`S3 = +0.50 t=+2.7`**, **`S4 = +0.62 t=+3.2`** overall; **`+0.76 / +1.02`** in Kết Đan), driven by `lore`, `poe`, and `ab` relaxing gear expectations on `BL 5–6` kits.
   - **Squad 5 (`w25–w30`, `BL 4`) & Squad 6 (`w31–w34`, `BL 4`):** **Snapped right back to Squad 1 baseline (`S5 = -0.11 t=-0.5`, `S6 = +0.04 t=+0.1`; `w32–w34 = -0.13 t=-0.5`!)**—proving Squad 6's `5.221` raw mean (`w32: 4.60`, `w33: 4.80`) is **100% real wave composition** (`38.7%` Elo, `2.58` arts, `83%` `0` named gear, trap-heavy skeletons), NOT harsh Squad 6 grading!
5. **Final `Lore vs. Mech4` Decoupling & Mechanical Echo-Chamber Lock-In (`2,510` Reviews):**
   - Across all `502` builds, `PoE`, `StS`, and `AB` form ONE fused mechanical axis (**`r = 0.921–0.934`**, staying `0.93–0.96` across Squads 3–6), strongly anchored to `realm_elo_pct` (`AB ρ = +0.748`, OLS `t = +25.3`).
   - Meanwhile, **`Lore` (`7.038`) sits `+0.903` points above `Mech4` (`6.135`)**—exploding to **`+1.671` in Squad 6 (`+2.46` in `w33`, `Spread = 3.00`!)**, where `Lore ↔ AB` collapsed to **`r = 0.444`**, `Lore ↔ StS` to **`0.486`**, and `Lore ↔ PoE` to **`0.498`**!
6. **Three Distinct Signals Emerged Across `n = 502`:**
   - **Signal 1 (`Fantasy / Lore`):** `Lore` (`+0.72` above comp; correlates most with `full_sets` `+0.473`, `named_items` `+0.434`, `focal_layers` `+0.417`; weak on Elo `+0.208`).
   - **Signal 2 (`Mechanical Craft & Pilotability`):** `PoE / StS / AB` (`r = 0.92–0.93`; correlates strongly with `realm_elo_pct` `+0.64–0.75`, `dead_mods` OLS `-0.34`, zero P0 traps, Goldilocks `3–7` art clarity).
   - **Signal 3 (`World-Balance & Stature Integrity`):** `GM` (`S5 -0.56, S6 -0.48` OLS; uniquely splits from `PoE/StS/AB` by `3.5–5.0` points on overtuned `Verdant Cycle` / `Pine Wave` Stage-0 outliers like `bao_nham_tinh`, `quyen_tieu_mach`, `dich_kinh_lam`, `luc_thanh_sam`).

---

## 1. Full 6-Squad & Cross-Advisor Calibration Audit (`Squad 1`–`Squad 6`, `n = 502`)

### 1.1 Overall & 6-Squad Score Distributions (`2,510` Advisor Reviews)

| Metric / Advisor | **ALL (`w01–w34`, `n=502`)**<br>Mean / Med / SD (`>=8.5` / `<=4.5`) | **S1 (`w01–w06`, `90`)** | **S2 (`w07–w12`, `90`)** | **S3 (`w13–w18`, `90`)** | **S4 (`w19–w24`, `90`)** | **S5 (`w25–w30`, `90`)** | **S6 (`w31–w34`, `52`)** |
|---|---|---|---|---|---|---|---|
| **5-Advisor Composite** | **6.315** / 6.40 / 1.514 (`6.6%` / `12.2%`) | **6.522** / 6.80 / 1.57 | **6.531** / 6.60 / 1.51 | **6.524** / 6.70 / 1.56 | **6.460** / 6.45 / 1.32 | **6.171** / 6.00 / 1.38 | **5.221** / 5.20 / 1.44 |
| **Mech4 Mean** *(GM/PoE/StS/AB)* | **6.135** / 6.25 / 1.610 (`5.6%` / `17.3%`) | 6.368 | 6.381 | 6.357 | 6.268 | 6.021 | **4.887** (`44.2% <=4.5`) |
| **Lore (`lore-advisor`)** | **7.038** / 7.50 / 1.521 (**`23.1%`** / `8.2%`) | 7.139 (`24%`/`11%`) | 7.133 (`30%`/`9%`) | 7.194 (`27%`/`8%`) | 7.228 (`22%`/`3%`) | 6.772 (`17%`/`6%`) | **6.558** (`15%`/`15%`) |
| **GM (`game-master`)** | **6.208** / 6.50 / 1.602 (`10.4%` / `20.7%`) | 6.578 (`18%`/`14%`) | 6.694 (`18%`/`11%`) | 6.361 (`10%`/`18%`) | 6.150 (`7%`/`22%`) | 5.928 (`6%`/`22%`) | **5.048** (`0%`/`48%`) |
| **PoE (`poe-vet`)** | **6.003** / 6.00 / 1.728 (`9.8%` / **`25.9%`**) | 6.239 (`12%`/`23%`) | 6.222 (`10%`/`22%`) | 6.278 (`10%`/`16%`) | 6.311 (`13%`/`21%`) | 5.867 (`9%`/`26%`) | **4.442** (`0%`/`64%`) |
| **StS (`sts-vet`)** | **6.190** / 6.50 / 1.695 (`11.8%` / `23.5%`) | 6.372 (`14%`/`20%`) | 6.389 (`14%`/`23%`) | 6.522 (`14%`/`17%`) | 6.161 (`9%`/`24%`) | 6.144 (`11%`/`20%`) | **5.087** (`4%`/`46%`) |
| **AB (`autobattler-vet`)** | **6.137** / 6.00 / 1.751 (`12.4%` / `24.7%`) | 6.283 (`12%`/`23%`) | 6.217 (`16%`/`26%`) | 6.267 (`14%`/`22%`) | 6.450 (`17%`/`17%`) | 6.144 (`8%`/`21%`) | **4.971** (`4%`/`50%`) |
| **`Lore − Mech4` Gap** | **`+0.903`** / `+0.75` / 1.235 `[-1.8, +4.8]` | `+0.771` | `+0.753` | `+0.838` | `+0.960` | `+0.751` | **`+1.671`** *(w33: **`+2.46`**!)* |
| **Advisor Spread (`max−min`)** | **1.827** / 1.50 / 1.079 `[0.0, 6.0]` | `1.689` | `1.733` | `1.800` | `1.883` | `1.639` | **`2.500`** *(w33: **`3.00`**!)* |
| **Tier Grades (`S/A/B/C/D`)** | `14 / 90 / 126 / 161 / 111` | **`0`** `/25/25/24/16` | **`5`** `/18/23/25/19` | **`4`** `/17/29/24/16` | **`1`** `/18/22/33/16` | **`4`** `/9/21/37/19` | **`0`** `/3/6/18/25` |
| **Verdicts (`mp/str/sol/flw/brk`)** | `38 / 147 / 136 / 148 / 33` | `11/31/23/19/6` | `13/24/21/29/3` | `6/33/26/18/7` | `4/26/32/24/4` | `4/25/26/29/6` | `0/8/8/29/7` |
| **Tail (`Comp >=9 / <=3`)** | `12` / `15` (`Ind>=9.5`: `41/2510`) | **`0`** / `3` (`3/450`) | `4` / `1` (`14/450`) | `3` / `5` (`12/450`) | `1` / **`0`** (`5/450`) | `4` / `2` (`7/450`) | `0` / `4` (`0/260`) |

#### Advisor Offsets (`Advisor − Composite`) Across Squads 1–6
| Scope | **Lore** | **GM** | **PoE** | **StS** | **AB** | Key Behavioral Note |
|---|---:|---:|---:|---:|---:|---|
| **ALL (`n=502`)** | **`+0.723`** | `-0.107` | **`-0.312`** | `-0.125` | `-0.178` | Lore sits `+0.903` above Mech4; PoE is the harshest overall lens. |
| **S1 (`w01–w06`)** | `+0.617` | `+0.056` | `-0.283` | `-0.150` | `-0.239` | Tightest balance, but compressed upper ceiling (`0` S-tiers). |
| **S2 (`w07–w12`)** | `+0.602` | `+0.163` | `-0.309` | `-0.142` | `-0.314` | GM generous on boss gimmicks; AB strict on low-Elo clones. |
| **S3 (`w13–w18`)** | `+0.670` | `-0.163` | `-0.247` | `-0.002` | `-0.258` | StS rewards 3–5 art elegance; GM tightens on generic gear. |
| **S4 (`w19–w24`)** | `+0.768` | **`-0.310`** | `-0.149` | **`-0.299`** | `-0.010` | GM hammers `w20` `Verdant Cycle` Elo inflation; StS hammers `w24`. |
| **S5 (`w25–w30`)** | `+0.601` | `-0.243` | `-0.304` | `-0.027` | `-0.027` | Cleanest mechanical convergence; GM polices `w28` `Verdant Cycle` cluster. |
| **S6 (`w31–w34`)** | **`+1.337`** | `-0.173` | **`-0.779`** | `-0.135` | `-0.250` | **Extreme polarization (`Spread 2.50`):** `lore-s6` celebrates poetic backstories on broken `BL 4` kits while `poe-s6` (`63.5% <=4.5`) zeroes out 0-art / 0-beast / 7-dead-mod traps! |

---

### 1.2 Inter-Advisor Correlation Matrix — Final `n = 502` (`2,510` Reviews)

**Overall (`n = 502`, Pearson `r` / Spearman `ρ`):**

| Advisor | **Lore** | **GM** | **PoE** | **StS** | **AB** |
|---|---:|---:|---:|---:|---:|
| **Lore** | `1.000 / 1.000` | `0.767 / 0.746` | `0.658 / 0.625` | `0.620 / 0.587` | `0.589 / 0.551` |
| **GM** | `0.767 / 0.746` | `1.000 / 1.000` | `0.823 / 0.802` | `0.816 / 0.796` | `0.803 / 0.783` |
| **PoE** | `0.658 / 0.625` | `0.823 / 0.802` | `1.000 / 1.000` | **`0.934 / 0.928`** | **`0.923 / 0.918`** |
| **StS** | `0.620 / 0.587` | `0.816 / 0.796` | **`0.934 / 0.928`** | `1.000 / 1.000` | **`0.921 / 0.916`** |
| **AB** | `0.589 / 0.551` | `0.803 / 0.783` | **`0.923 / 0.918`** | **`0.921 / 0.916`** | `1.000 / 1.000` |

**Per-Squad Trajectory (`S1`–`S6`, Pearson `r`):**

| Advisor Pair | S1 | S2 | S3 | S4 | S5 | S6 | Final Structural Verdict |
|---|---:|---:|---:|---:|---:|---:|---|
| `PoE ↔ StS` | `0.904` | `0.943` | `0.951` | `0.947` | `0.936` | **`0.950`** | Permanently fused (`r ≈ 0.94–0.95`) |
| `StS ↔ AB` | `0.838` | `0.918` | `0.962` | `0.949` | `0.948` | **`0.948`** | Permanently fused (`r ≈ 0.95`) |
| `PoE ↔ AB` | `0.914` | `0.889` | `0.938` | `0.952` | `0.943` | `0.928` | Permanently fused (`r ≈ 0.92–0.95`) |
| `Lore ↔ GM` | `0.838` | `0.782` | `0.809` | `0.702` | `0.780` | **`0.676`** | Steadily weakens on low-tier / overtuned cast |
| `Lore ↔ PoE` | `0.780` | `0.703` | `0.634` | `0.574` | `0.660` | **`0.498`** | **Decouples below `0.50` (`R² < 25%`)!** |
| `Lore ↔ StS` | `0.787` | `0.655` | `0.595` | `0.472` | `0.607` | **`0.486`** | **Decouples below `0.50`!** |
| `Lore ↔ AB` | `0.656` | `0.572` | `0.610` | `0.539` | `0.619` | **`0.444`** | **Lowest pair in the entire study (`R² = 20%`)!** |

---

### 1.3 Separating Wave Composition (`w32–w34` Traps!) from True 6-Squad Drift

**6-Squad Composition Profile (`n = 502`):**

| Squad (`n`) | Realm Mix (`HT / NA / KD / TC / LK`) | Mean `BL` | Mean Arts | Mean KS | Mean Dead | `0` Named Gear | Full Sets | Mean `Elo%` |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| **S1 (`90`)** | `3 / 38 / 45 / 2 / 2` | **7.43** | **7.92** | **1.31** | `0.88` | `19` (`21%`) | **53** (`59%`) | `60.4%` |
| **S2 (`90`)** | `0 / 0 / 71 / 19 / 0` | **7.00** | `6.62` | `0.26` | `0.41` | `26` (`29%`) | **50** (`56%`) | `53.5%` |
| **S3 (`90`)** | `0 / 1 / 45 / 33 / 11` | **6.08** | `5.22` | `0.17` | `0.57` | `42` (`47%`) | `18` (`20%`) | `57.0%` |
| **S4 (`90`)** | `0 / 1 / 13 / 75 / 1` | **5.01** | `5.13` | `0.02` | **`1.10`** | `73` (`81%`) | `10` (`11%`) | `63.2%` |
| **S5 (`90`)** | `0 / 0 / 20 / 53 / 17` | **4.02** | `3.13` | `0.02` | `0.47` | `71` (`79%`) | `10` (`11%`) | **`66.8%`** |
| **S6 (`52`)** | `0 / 0 / 0 / 46 / 6` | **`4.00`** | **`2.58`** | **`0.00`** | `0.85` | **`43` (`83%`)** | **`3` (`6%`)** | **`38.7%`** |

**Squads 5–6 Wave Trajectory (`w25–w34`) Showing Exact `w32–w34` Trap Cluster:**

| Wave | Sq (`n`) | Comp | Lore | Mech4 | `Lore−M4` | Spread | Arts | Dead | `Elo%` | `0` Named | Wave Story |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| **`w25`** | S5 (`15`) | `6.41` | `7.03` | `6.25` | `+0.78` | `1.80` | `3.60` | `0.20` | `60.1%` | `8` | Three `BL 4` Kết Đan S-tiers (`luc_thuong_lam` `9.10`, `bao_te_hai` `9.00`, `vu_ngo_dong` `9.00`)! |
| **`w26`** | S5 (`15`) | `5.89` | `6.97` | `5.62` | `+1.35` | `2.00` | `2.67` | `0.20` | `44.9%` | `12` | Lean `BL 4` KD/TC + `van_nhan_huong` (6.24s > 6.0s clock). |
| **`w27`** | S5 (`15`) | `5.81` | `6.40` | `5.67` | `+0.73` | `1.70` | `2.53` | `1.47` | `64.3%` | `11` | `13` Luyện Khí builds (`du_chuc_nhi` `8.60` vs `nhieu_ha_loi` `3.00`, `9/11` dead mods). |
| **`w28`** | S5 (`15`) | `6.55` | `6.57` | `6.55` | **`+0.02`** | `1.60` | `3.87` | `0.13` | **`93.8%`** | `14` | `#003 cung_mac_suong` (`9.30` S!) + 11-build `Verdant Cycle` Trúc Cơ inflation cluster (`GM` pushed back!). |
| **`w29`** | S5 (`15`) | `6.50` | `6.90` | `6.40` | `+0.50` | `1.10` | `2.93` | `0.33` | `76.8%` | `12` | Clean 2–6 art Trúc Cơ (`ung_le_am` `8.40`, `bang_lanh_toi` `8.10`). |
| **`w30`** | S5 (`15`) | `5.87` | `6.77` | `5.64` | `+1.12` | `1.63` | `3.20` | `0.47` | `61.1%` | `14` | Mid-Elo `BL 4` Trúc Cơ. |
| **`w31`** | S6 (`15`) | `6.11` | `6.70` | `5.96` | `+0.74` | `2.07` | `3.27` | `0.40` | `50.6%` | `11` | Healthy `BL 4` Trúc Cơ (`cu_van_ly` `8.20`); OLS `w31 = +0.34`. |
| **`w32`** | S6 (`15`) | **`4.60`** | `6.13` | **`4.22`** | **`+1.92`** | `2.60` | `2.53` | `0.73` | **`36.8%`** | `13` | Trap wave: `kim_tich_phuc` (`2.40`, 1 art), `giai_van_tieu` (`3.30`, 0-beast tree), `tuong_ngoc_can` (`5.20`). |
| **`w33`** | S6 (`15`) | **`4.80`** | `6.77` | **`4.31`** | **`+2.46`** | **`3.00`** | `2.33` | **`1.53`** | **`20.5%`** | `12` | Bottom-quintile Trúc Cơ trap wave: `on_tich_nhai` (`2.20`, `5/5` dead), `sam_van_nuong` (`4.40`, `7/9` dead), `co_ky_am` (`4.70`, `8.5` Lore vs `3.0` PoE/AB!). |
| **`w34`** | S6 (`7`) | `5.56` | `6.71` | `5.27` | `+1.45` | `2.14` | **`1.71`** | `0.57` | `56.2%` | `7` | Polarized 2-art LK finale: `chuc_du_am` (`8.30`) & `bao_thinh_trieu` (`8.00`) vs `gia_chi_lo` (`2.20`, 1 zero-dmg art!). |

#### Full 6-Squad OLS Calibration Matrix (`n = 502`, Controlling for Realm, Arts, KS, Dead Mods, Elo%, Named Gear, Full Sets & `only_tag` Strips)

| Target | **Full Sample (`n=502`, ref=S1)**<br>`R²` · `S2` · **`S3`** · **`S4`** · **`S5`** · **`S6`** | **S6 Split (`w31` vs `w32–w34`)** | **Kết Đan Only (`n=194`, ref=S1)**<br>`R²` · `S2` · `S3` · `S4` · **`S5`** | **Trúc Cơ Only (`n=226`, ref=S2)**<br>`R²` · `S3` · `S4` · **`S5`** · **`S6`** |
|---|---|---|---|---|
| **Composite** | `0.628` · `+0.13` · **`+0.50 (+2.7)`** · **`+0.62 (+3.2)`** · **`-0.11 (-0.5)`** · **`+0.04 (+0.1)`** | `w31 +0.34` · **`w32–34 -0.13 (-0.5)`** | `0.766` · `+0.43` · `+0.76` · `+1.02` · **`+0.02 (+0.1)`** | `0.526` · `+0.61` · `+0.46` · **`-0.13`** · **`-0.07`** |
| **Mech4** | `0.643` · `+0.18` · **`+0.47 (+2.5)`** · **`+0.50 (+2.5)`** · `-0.18 (-0.8)` · `-0.06 (-0.3)` | `w31 +0.36` · `w32–34 -0.30 (-1.1)` | `0.774` · `+0.47` · `+0.73` · `+0.93` · **`+0.02 (+0.1)`** | `0.564` · `+0.60` · `+0.32` · `-0.19` · `-0.13` |
| **`lore-advisor`** | `0.470` · `-0.06` · **`+0.63 (+2.9)`** · **`+1.11 (+4.8)`** · `+0.16 (+0.6)` · `+0.43 (+1.5)` | `w31 +0.28` · `w32–34 +0.52 (+1.6)` | `0.630` · `+0.26` · `+0.91` · `+1.37` · **`+0.02 (+0.1)`** | `0.320` · `+0.65` · `+1.01` · `+0.13` · `+0.14` |
| **`game-master`** | `0.532` · `+0.11` · `+0.14` · `+0.15` · **`-0.56 (-2.2)`** · `-0.48 (-1.7)` | `w31 -0.24` · `w32–34 -0.62 (-1.9)` | `0.697` · `+0.49` · `+0.44` · `+0.77` · `-0.47 (-1.4)` | `0.412` · `+0.16` · `-0.09` · `-0.61` · **`-1.00 (-2.0)`** |
| **`poe-vet`** | `0.605` · `+0.21` · **`+0.66 (+3.1)`** · **`+0.85 (+3.7)`** · `+0.06 (+0.3)` · `-0.05 (-0.2)` | `w31 +0.23` · `w32–34 -0.21 (-0.7)` | `0.687` · `+0.59` · `+1.03` · `+1.23` · `+0.38 (+1.0)` | `0.559` · `+0.99` · `+0.89` · `+0.21` · `+0.07` |
| **`sts-vet`** | `0.594` · `+0.10` · **`+0.47 (+2.2)`** · `+0.20 (+0.9)` · `-0.33 (-1.3)` · `-0.17 (-0.6)` | `w31 +0.42` · `w32–34 -0.49 (-1.6)` | `0.712` · `+0.22` · `+0.53` · `+0.57` · `-0.37 (-1.1)` | `0.549` · `+0.69` · `+0.16` · `-0.11` · `+0.26` |
| **`autobattler-vet`** | `0.668` · `+0.28` · **`+0.60 (+3.0)`** · **`+0.79 (+3.7)`** · `+0.11 (+0.5)` · `+0.44 (+1.7)` | **`w31 +1.02 (+3.1)`** · `w32–34 +0.12` | `0.803` · `+0.57` · `+0.90` · `+1.15` · `+0.53 (+1.7)` | `0.598` · `+0.55` · `+0.34` · `-0.24` · `+0.16` |

#### Final Calibration Summary Across All 6 Squads:
1. **`w32–w34`'s raw collapse (`4.60 / 4.80 / 5.56`) is 100% genuine wave composition, NOT Squad 6 bias:** In full-sample OLS, **`w32–w34 = -0.13 (t = -0.5)`** and **`S6 = +0.04 (t = +0.1)`**; inside Trúc Cơ, `S6 vs S2 = -0.07 (t = -0.2)`. Squad 5 (`-0.11` overall, `+0.02` in Kết Đan!) and Squad 6 (`+0.04`) BOTH snapped straight back to Squad 1's strict baseline!
2. **Where Real Calibration Drift Lives (Must Be Accounted For at Roundtable):**
   - **Squad 3 (`+0.50`) & Squad 4 (`+0.62`) Middle-Wave Inflation:** Relative to S1/S5/S6 on identical observables, S3 and S4 ran ~`+0.5` to `+0.6` generous (peaking at `+1.0` in Kết Đan OLS for `lore`, `poe`, `ab`).
   - **Squad 1 Ceiling Compression (`0` S-tiers, `max 8.70`):** Top S1 icons (`quan_hoai_son`, `thai_le_tuyet`, `han_tu_nguu`, `chan_dinh_lan`, `ta_thanh_loan`) were capped `~0.4` below S2/S3/S5's `9.0–9.5` ceiling.
   - **GM Progressive Stature Tightening (`S5 -0.56`, `S6 -0.48`, Trúc Cơ `S6 -1.00`):** As the swarm encountered `w20`/`w28` `Verdant Cycle` inflation and `w32–w34` generic skeletons, `gm-s5` and `gm-s6` enforced a much stricter world-progression standard than `gm-s2` (`+0.49` in KD).

---

## 2. Final Correlation Autopsy (`n = 502`) & The Goldilocks Art-Count Curve

### 2.1 Full 20-Feature Correlation Matrix (`n = 502`)

| Feature (`all_packets_data` / `assign_build_levels`) | **Composite (`r` / `ρ`)** | **Mech4 (`r` / `ρ`)** | **Lore (`ρ`)** | **GM (`ρ`)** | **PoE (`ρ`)** | **StS (`ρ`)** | **AB (`ρ`)** | Structural Interpretation (`n = 502`) |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| **`realm_elo_pct`** | **`+0.624` / `+0.606`** | **`+0.676` / `+0.662`** | `+0.208` | `+0.467` | `+0.639` | `+0.645` | **`+0.748`** | #1 predictor across all 502 builds (OLS `t=+18.6`, AB `t=+25.3`). |
| **`elo_vs_median`** *(non-LK, `n=465`)* | `+0.490` / **`+0.580`** | `+0.540` / **`+0.636`** | `+0.184` | `+0.447` | `+0.614` | `+0.619` | **`+0.722`** | Strong monotonic mechanical signal; GM decouples on `>1.8x` cheese! |
| **`focal_layers`** (`0–5`) | **`+0.409` / `+0.399`** | `+0.387` / `+0.370` | `+0.417` | **`+0.430`** | `+0.354` | `+0.347` | `+0.288`** | Best structural-cohesion metric in old codebase! |
| **`full_sets_count`** | **`+0.386` / `+0.385`** | `+0.347` / `+0.344` | **`+0.473`** | `+0.415` | `+0.305` | `+0.326` | `+0.277` | Strongest Lore/identity predictor. |
| **Old `mimic_rating`** (`trap=0..apex=4`) | `+0.353` / `+0.365` | `+0.360` / `+0.373` | `+0.232` | `+0.416` | `+0.334` | `+0.328` | `+0.348` | Drops to **`ρ = +0.225`** outside `trap` (`n=432`)! |
| **`named_items_count`** | `+0.331` / `+0.320` | `+0.291` / `+0.275` | `+0.434` | `+0.378` | `+0.252` | `+0.245` | `+0.179` | Strong Lore/GM signal; weak for AB (`+0.179`). |
| **`enabler_layers`** (`0–5`) | `+0.282` / `+0.286` | `+0.258` / `+0.258` | `+0.322` | `+0.337` | `+0.249` | `+0.227` | `+0.169` | Solid positive structural signal. |
| **`synergy_coherence`** | `+0.267` / `+0.187` | `+0.257` / `+0.165` | `+0.241` | `+0.191` | `+0.165` | `+0.163` | `+0.120` | Still broken by small denominators (`2/4` false traps) & unscoped trees! |
| **`scoped_mods_matched`** | `+0.199` / `+0.209` | `+0.182` / `+0.188` | `+0.227` | `+0.235` | `+0.224` | `+0.143` | `+0.113` | Modest positive once `0`-mod `BL 4` skeletons enter. |
| **Old `build_level` (`0–10`)** | **`+0.199` / `+0.207`** | **`+0.202` / `+0.203`** | `+0.149` | `+0.276` | `+0.209` | `+0.165` | **`+0.117`** | **FAILS (`R² = 4.0%`): `0/14` S-tiers at `BL 8–9`!** |
| **`combat_roles_count`** | `+0.200` / `+0.180` | `+0.213` / `+0.180` | `+0.102` | `+0.180` | `+0.205` | `+0.142` | `+0.144` | Only separates `1–2` art skeletons from `3+` arts (zero signal above `BL 5`). |
| **`distinct_mechanics_count`** | `+0.160` / `+0.130` | `+0.189` / `+0.154` | `-0.022` | `+0.125` | `+0.188` | `+0.116` | `+0.151` | Same: separates bare `1`-art kits, negative above `BL 6`. |
| **`content_level`** | `+0.133` / `+0.143` | `+0.137` / `+0.148` | `+0.081` | `+0.197` | `+0.140` | `+0.141` | `+0.089` | Properly near-orthogonal. |
| **`thien_phu_sum`** | `+0.037` / `+0.118` | `+0.065` / `+0.135` | `+0.005` | `+0.156` | `+0.124` | `+0.126` | `+0.103` | Weak. |
| **`mechanic_arts_count`** | `+0.050` / `+0.076` | `+0.066` / `+0.087` | `-0.006` | `+0.107` | `+0.139` | `+0.030` | `+0.042` | **Non-linear inverted-U!** |
| **`arts_count` (`unlocked`)** | **`+0.014` / `+0.058`** | `+0.031` / `+0.069` | `-0.020` | `+0.088` | `+0.120` | `+0.012` | `+0.027` | **Inverted-U Goldilocks (`3–7` peak); negative in OLS (`-0.068, t=-2.5`)!** |
| **`keystone_count`** | **`-0.006` / `+0.083`** | `+0.005` / `+0.084` | `+0.026` | `+0.097` | `+0.097` | `+0.067` | `+0.045` | **Near zero (`r = -0.006`), yet hard-gated Lv 8–9!** |
| **`wards_count`** | `-0.089` / `-0.109` | `-0.074` / `-0.101` | `-0.135` | `-0.108` | `-0.094` | `-0.116` | `-0.078` | Slightly negative. |
| **`only_tag_stripped_count`** | `-0.131` / `-0.108` | `-0.126` / `-0.110` | `-0.080` | `-0.103` | `-0.108` | `-0.110` | `-0.099` | Rare P0 killer. |
| **`scoped_mods_dead`** | **`-0.299` / `-0.171`** | **`-0.281` / `-0.152`** | `-0.217` | `-0.173` | `-0.151` | `-0.152` | `-0.113` | **Strongest negative predictor (OLS `-0.362, t=-10.3`)!** |

### 2.2 The Goldilocks Art-Count Curve & Non-Monotonic `BL`/`mimic` Breakdown (`n = 502`)

**Active Art Count Inverted-U (`n = 502`):**

| Active Arts | `n` | Mean Comp | Old `BL` | Grade **S** | Grade **S/A** (`%`) | Grade **D** (`%`) | Mean `Elo%` | Design Takeaway |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| **`1–2` arts** | `61` | **5.45** | `4.00` | `0` | `5` (`8.2%`) | **`25` (`41.0%`)** | `48.8%` | Under-built skeleton risk (rare 2-art gems: `chuc_du_am` `8.30`, `bao_thinh_trieu` `8.00`). |
| **`3–5` arts** | `219` | **6.56** | `5.22` | **`8`** | `50` (`22.8%`) | **`32` (`14.6%`)** | **`63.2%`** | **GOLDILOCKS PEAK #1** (lowest D-rate, highest Elo%, most S-tiers!). |
| **`6–7` arts** | `140` | **6.61** | `6.38` | **`6`** | **`37` (`26.4%`)** | `24` (`17.1%`) | `59.0%` | **GOLDILOCKS PEAK #2** (`14/14` S-tiers sit inside `3–7` arts!). |
| **`8–9` arts** | `51` | **5.93** | `6.98` | `0` | `6` (`11.8%`) | **`18` (`35.3%`)** | `46.6%` | Bloat cliff—yet old `BL` climbs to `6.98`! |
| **`10+` arts** | `31` | **5.60** | **`7.42`** | `0` | `6` (`19.4%`) | **`12` (`38.7%`)** | `52.9%` | **Highest old `BL` (`7.42`), `1.0` full point worse than `3–7` arts!** |

**Old `build_level` & `mimic_rating` Breakdown (`n = 502`):**

| Old Bucket | `n` | Mean Comp | Med | SD | Min–Max | Verdicts (`mp / str / sol / flw / brk`) | Grade **S** | S/A (`>=7.8`) |
|---|---:|---:|---:|---:|---|---|---:|---:|
| **`BL 9`** (`apex`) | `10` | **7.02** | 7.55 | 1.53 | `4.1–8.6` | `1 / 6 / 1 / 2 / 0` | **`0`** | `4` |
| **`BL 8`** (`high`) | `28` | **7.22** | 7.25 | 1.02 | `5.2–8.7` | `6 / 11 / 7 / 4 / 0` | **`0`** | `11` |
| **`BL 7`** | `142` | **6.36** | 6.40 | 1.52 | `2.6–9.5` | `16 / 38 / 36 / 45 / 7` | **`5`** | `30` |
| **`BL 6`** | `89` | **6.59** | 6.70 | 1.58 | `1.9–9.5` | `7 / 33 / 26 / 16 / 7` | **`4`** | `24` |
| **`BL 5`** | `93` | **6.36** | 6.40 | 1.42 | `2.6–9.2` | `4 / 26 / 32 / 25 / 6` | **`1`** | `19` |
| **`BL 4`** | `140` | **5.83** | 5.90 | 1.48 | `2.2–9.3` | `4 / 33 / 34 / 56 / 13` | **`4`** | `16` |
| **`mimic = solid`** | `90` | **6.91** | 6.90 | 1.33 | `3.2–9.5` | `16 / 31 / 24 / 17 / 2` | `5` | `29` |
| **`mimic = partial`** | `304` | **6.35** | 6.30 | 1.35 | `2.2–9.5` | `13 / 90 / 97 / 91 / 13` | **`8`** | **`54`** |
| **`mimic = trap`** | `70` | **4.95** | 4.70 | **1.71** | **`1.9–9.2`** | **`2 / 9 / 7`** `/ 34 / 18` | **`1`** | **`6`** |

- **Within-Realm `build_level` Correlations (`n = 502`):** `nguyen_anh (40)`: `ρ = +0.184` · `ket_dan (194)`: `ρ = +0.189` · `truc_co (228)`: `ρ = +0.415` *(solely from `BL 4` `w32–w33` low-Elo skeletons)* · `luyen_khi (37)`: **`ρ = +0.098`**.
- **Top Blocking Gates Across All `104` S/A Builds (`89/104 = 85.6%` trapped at `BL 4–7`!):** `lv8_deep_dao_do` (`24`), `lv8_cross_layer_synergy` (`16`), `lv7_synergy_pillars` (`14`), `lv6_signature_pillar` (`11`), **`lv5_multi_tech` (`10` — jailed 4 S-tiers at `BL 4`!)**, `lv8_mechanic_depth` (`10`), `lv8_active_way` (`9`), `lv7_mechanic_kit` (`8`), `lv6_tag_baseline` (`8` — the false-trap killer!), `lv8_build_thesis` (`6`), `lv5_build_focus` (`6`).

---

### 2.3 Final Top 15 False Positives (`n = 502`: High `BL` / Clean Mimic, Crushed by Advisors)

| # | Build (`cast_id`) | Wave / Realm | Old `BL` / `mimic` | Comp (Rank) | Advisor Vector (`L/GM/PoE/StS/AB`) | Verdict | Why Old Rubric Fooled Itself |
|---:|---|---|---|---:|---|---|---|
| 1 | **Thang Vô Tạ** (`thang_vo_ta`) | `w01` · KD | **`BL 9` / `apex`** | **4.10** (#463) | `4.5 / 4.5 / 3.5 / 4.0 / 4.0` | `flawed` | `only_tag_stripped = 3` dodged `>=4` trap gate—deletes 3/9 arts incl. `Brush the Sleeve`! |
| 2 | **Từ Nhật Minh** (`tu_nhat_minh`) | `w01` · NA | **`BL 9` / `apex`** | **4.70** (#425) | `4.5 / 4.0 / 4.0 / 5.0 / 6.0` | `flawed` | 7 contradictory Keystones + 18-line overbudget sword praised as `apex`! |
| 3 | **Dương Minh Chính** (`duong_minh_chinh`) | `w05` · NA | **`BL 7` / `solid`** | **3.20** (#485) | `4.0 / 3.5 / 2.5 / 2.5 / 3.5` | `broken` | 4 dead Light mods, `Keen Edge` wiping block, `-15%` self-nerf flag—labeled `solid`! |
| 4 | **Ngụy Thiết Luật** (`nguy_thiet_luat`) | `w05` · NA | **`BL 7` / `solid`** | **3.20** (#486) | `4.0 / 3.0 / 2.5 / 3.0 / 3.5` | `broken` | `Keen Edge` erases **`+107` invested block**—labeled `BL 7 / solid`! |
| 5 | **Tô Dưỡng Chi** (`to_duong_chi`) | `w03` · NA | **`BL 7`** / `trap` | **2.60** (#495) | `3.0 / 2.5 / 2.0 / 2.5 / 3.0` | `broken` | Holds `BL 7` ("Coherent Synergy Engine") while `only_tag` strips **8/13 arts** (entire Main T3 Canon)! |
| 6 | **La Trọng Tín** (`la_trung_tin`) | `w05` · NA | **`BL 7`** / `trap` | **2.80** (#492) | `3.5 / 2.5 / 2.5 / 2.5 / 3.0` | `broken` | `100%` coherence earned `BL 7` while `Keen Edge` + `Layered Earth` yield `0` block & `0` evade! |
| 7 | **Thẩm Trọng Bình** (`tham_trung_binh`) | `w02` · NA | **`BL 8` / `high`** | **5.20** (#380) | `5.5 / 5.0 / 5.5 / 5.0 / 5.0` | `flawed` | `13` arts + `3` KS cleared `BL 8` while wearing 3 full artifacts under `Open Sky` (`-30%`). |
| 8 | **Đỗ Tinh Hà** (`do_tinh_ha`) | `w02` · NA | **`BL 8` / `high`** | **5.40** (#355) | `7.5 / 5.0 / 4.5 / 5.5 / 4.5` | `flawed` | 1 gate from `BL 9`, yet 3pc wipes his own `Heavenly Pivot` Weights + `Keen Edge` deletes 45 block. |
| 9 | **Chử Xích Thiết** (`chu_xich_thiet`) | `w06` · KD | **`BL 7` / `partial`** | **4.30** (#457) | `5.5 / 4.0 / 4.0 / 4.5 / 3.5` | `flawed` | `13/13` mods hid `Fire Feeds Fire` halving Water quench + guaranteed 6s/8s self-blast. |
| 10 | **Hướng Vãn Chu** (`huong_van_chu`) | `w12` · TC | **`BL 7` / `solid`** | **5.50** (#349) | `6.0 / 5.5 / 4.0 / 6.0 / 6.0` | `solid` | `95.1%` Elo earned `solid` while her signature 2pc `Evening Ferry` set is **100% dead**! |
| 11 | **Khúc Thanh Điện** (`khuc_thanh_dien`) | `w13` · TC | **`BL 7` / `partial`** | **5.20** (#383) | `9.0 / 4.0 / 4.5 / 4.5 / 4.0` | `flawed` | `21/21` matched mods hid `Overload Form` destroying Rain-Chain pause passives + `-25` evade melt. |
| 12 | **Mạc Vân Thư** (`mac_van_thu`) | `w16` · KD | **`BL 6`** / `trap` | **2.50** (#498) | `4.0 / 2.0 / 2.0 / 2.5 / 2.0` | `broken` | `BL 6` Heroine OOM-bricked by `Boundless Sea` (`1.0%` Kết Đan Elo). |
| 13 | **Trịnh Quang Chiếu** (`trinh_quang_chieu`) | `w18` · KD | **`BL 6`** / `trap` | **1.90** (#502) | `3.0 / 1.5 / 1.5 / 2.0 / 1.5` | `broken` | **#502/502 Dead Last!** Still `BL 6` despite `+55.5%` dead Light mods & `-30%` `Heaven's Eye` ward nerf. |
| 14 | **Bách Vong Ngôn** (`bach_vong_ngon`) | `w12` · KD | **`BL 7`** / `trap` | **2.90** (#491) | `3.5 / 3.0 / 2.5 / 3.5 / 2.0` | `broken` | `BL 7` from clone art count despite `0` zither arts, `2` dead `[artifact]` mods, and `2.5%` Elo. |
| 15 | **Giải Vân Tiêu** (`giai_van_tieu`) *(+ `gia_chi_lo`, `kim_tich_phuc`)* | `w32` · TC | `BL 4` / **`partial`** | **3.30** (#482) | `4.5 / 3.5 / 2.0 / 3.0 / 3.5` | `broken` | **`0/6` dead mods (`100%` coherence!)** passed as `partial` while **4/4 companion notables + `Beast-bonded`** sit 100% dead with `owned_beasts: []`! |

### 2.4 Final Top 15 False Negatives (`n = 502`: Capped at `BL 4–7` / `trap` or `partial`, Hailed as `8.3–9.5` Masterpieces)

| # | Build (`cast_id`) | Wave / Realm | Old `BL` / `mimic` | Rank & Comp | Advisor Vector (`L/GM/PoE/StS/AB`) | Arts / KS / Dead | Exact Gate That Unfairly Jailed It |
|---:|---|---|---|---:|---|---|---|
| 1 | **Cung Mặc Sương** (`cung_mac_suong`) | `w28` · TC | **`BL 4` / `partial`** | **#003 · 9.30** (S) | `9.5 / 9.0 / 9.0 / 9.5 / 9.5` | `4` / `0` / `0/16` | **`lv5_multi_tech`** (`aux = 0`!). **#3 build out of 502** jailed at `BL 4` purely for using a spotless single canon! |
| 2 | **Ngu Lam Sơn** (`ngu_lam_son`) | `w19` · NA | **`BL 5` / `trap`!!** | **#006 · 9.20** (S) | `9.5 / 9.5 / 9.0 / 9.0 / 9.0` | `7` / `0` / `2/4` | **`lv6_tag_baseline` (`2/4 = 50%`)!** Global #14 Great Sect Patriarch branded **`BL 5 / TRAP`** by small denominator! |
| 3 | **Hám Tàn Chung** (`ham_tan_chung`) | `w14` · KD | **`BL 6` / `partial`** | **#002 · 9.50** (S) | `10.0 / 9.0 / 9.5 / 9.5 / 9.5` | `3` / `0` / `0/4` | **`lv7_mechanic_kit`** (`3/4` arts!). Tied **#1 build of all 502**, labeled `partial`! |
| 4 | **Lục Thương Lẫm** (`luc_thuong_lam`) | `w25` · KD | **`BL 4` / `partial`** | **#008 · 9.10** (S) | `9.0 / 9.0 / 9.0 / 9.5 / 9.0` | `4` / `1` / `0/5` | **`lv5_multi_tech`** (`aux = 0`). 3pc `The Granary` + `-25%` Fire weakness S-tier boss stuck at `BL 4`! |
| 5 | **Bào Tế Hải** (`bao_te_hai`) | `w25` · KD | **`BL 4` / `partial`** | **#011 · 9.00** (S) | **`9.0 / 9.0 / 9.0 / 9.0 / 9.0`** | `4` / `0` / `0/6` | **`lv5_multi_tech`** (`aux = 0`). Unanimous `9.0` (`0.0` spread) galleon fortress stuck at `BL 4`! |
| 6 | **Vũ Ngô Đồng** (`vu_ngo_dong`) | `w25` · KD | **`BL 4` / `partial`** | **#012 · 9.00** (S) | `9.5 / 9.0 / 9.0 / 9.0 / 8.5` | `5` / `0` / `0/10` | **`lv5_multi_tech`** (`aux = 0`). 4th `BL 4` S-tier (`10/10` matched mods, `86.4%` Elo)! |
| 7 | **Yến Bội Ngọc** (`yen_boi_ngoc`) | `w11` · KD | **`BL 7` / `solid`** | **#001 · 9.50** (S) | **`9.5 / 9.5 / 9.5 / 9.5 / 9.5`** | `6` / `0` / `0/12` | **`lv8_deep_dao_do`** (`0/1` KS!). **#1 unanimous build of all 502** barred from `BL 8–9`! |
| 8 | **Cù Thúy Bách** (`cu_thuy_bach`) | `w14` · NA | **`BL 6` / `partial`** | **#005 · 9.20** (S) | `9.5 / 9.0 / 9.0 / 9.0 / 9.5` | `6` / `1` / `2/6` | **`lv7_synergy_coherence`** (`4/6 = 66.7% < 75%` small-denominator cliff). |
| 9 | **Dương Hảo Vũ** (`duong_hao_vu`) | `w15` · KD | **`BL 6` / `partial`** | **#007 · 9.10** (S) | `10.0 / 9.5 / 8.5 / 8.5 / 9.0` | `3` / `1` / `0/5` | **`lv7_mechanic_kit`** (`3/4` arts!). Cleanest `Ageless Pine` solver jailed at `BL 6 / partial`. |
| 10 | **La Tử Vi** (`la_tu_vi`) | `w07` · TC | **`BL 7` / `solid`** | **#009 · 9.00** (S) | **`9.0 / 9.0 / 9.0 / 9.0 / 9.0`** | `5` / `0` / `0/15` | **`lv8_deep_dao_do` + `lv8_mechanic_depth`** (`0` KS, `5/6` arts). Unanimous `9.0` boss gold standard. |
| 11 | **Thiệu Thanh Đài** (`thieu_thanh_dai`) | `w19` · KD | **`BL 5` / `trap`!!** | **#025 · 8.60** (A) | `8.5 / 8.5 / 8.5 / 8.5 / 9.0` | `6` / `0` / `3/5` | **`lv6_tag_baseline` (`2/5 = 40%`)!** `91.4%` KD masterpiece falsely branded `BL 5 / trap`! |
| 12 | **Dư Chúc Nhi** (`du_chuc_nhi`) | `w27` · LK | **`BL 4` / `partial`** | **#026 · 8.60** (A) | `9.0 / 8.5 / 8.5 / 8.5 / 8.5` | `4` / `0` / `0/11` | **`lv5_multi_gear`** (`1` gear slot). `11/11` matched Fire-fist LK prodigy (`67.2%` Elo). |
| 13 | **Viên Cô Yên** (`vien_co_yen`) | `w14` · TC | **`BL 6` / `partial`** | **#017 · 8.70** (A) | `9.0 / 8.5 / 8.5 / 8.5 / 9.0` | `3` / `0` / `1/15` | **`lv7_mechanic_kit`** (`3/4` arts!). `187`-word Trúc Cơ boss perfection (`86.0%` Elo). |
| 14 | **Lâm Dã Hạc** (`lam_da_hac`) | `w21` · TC | **`BL 5` / `trap`!!** | **#049 · 8.30** (A) | `8.0 / 8.0 / 8.5 / 8.0 / 9.0` | `5` / `0` / `3/8` | **`lv6_tag_baseline` (`5/8 = 62.5%`)!** `92.7%` Elo 1-HP comeback falsely branded `BL 5 / trap`! |
| 15 | **Chúc Dư Âm** (`chuc_du_am`) *(+ `bao_thinh_trieu` `8.00`)* | `w34` · LK | **`BL 4` / `partial`** | **#050 · 8.30** (A) | `8.5 / 8.0 / 8.0 / 8.5 / 8.5` | **`2`** / `0` / `0/4` | **`lv5_multi_tech` + `lv5_multi_gear` + `lv5_active_art_kit`!** Proves even a **2-art LK build** can be an A-tier Soul-bell jewel! |

---

## 3. Complete Edge-Case Stress-Test Suite — 20 Builds That Break Naive Rubrics (`w01–w34`)

Every candidate v3 scoring specification proposed at the Roundtable MUST be dry-run against these **20 real edge cases** spanning all 6 squads:

### Group A — Extreme Axis Polarization (Why Blended Averages Lie)
1. **Ôn Thủ Đăng (`on_thu_dang`, `w07`, `5.80` C, Spread `5.5`):** `Lore 9.5` vs `AB 4.0` (`L−M4 = +4.62`). S-tier lamp-chain oath, P0 Wall-mode self-disable. *(Twins: `tan_tuyet_than` Spread `6.0`; `khuc_thanh_dien` `L−M4 = +4.75`.)*
2. **Cơ Ký Âm (`co_ky_am`, `w33`, `4.70` D, Spread `5.5`, `L−M4 = +4.75`):** `Lore 8.5` (secret 2pc `The Second Copy` ghost chorus) vs `PoE 3.0 / AB 3.0` (`Add a Voice` HP-drop Catch-22 on 100% Soul damage + `0` curses for Grave Drum + `4/5` dead mods). *(Shared HP-vs-Soul Catch-22 with `on_tich_nhai` `#500` `2.20` & `bao_thu_xuong`.)*
3. **Tưởng Ngọc Cân (`tuong_ngoc_can`, `w32`, `5.20` C, Spread `5.0`, `L−M4 = +4.12`):** `Lore 8.5` (`Thumb on the Scale` roll-rigging + foresight) vs `PoE 3.5` (**All-Setup / Zero-Payoff Trap**: guaranteed crits & `Exposed` with zero damage art to cash them in + Wood herb tree on a Metal Elder!).
4. **Đới Kim Trục (`doi_kim_truc`, `w24`, `5.20` C, Spread `5.0`, `L−M4 = +4.12`):** `Lore 8.5` vs `StS 3.5 / PoE 4.0 / AB 4.0` (`0/5` `c_art > 0` arts starving `Cloud in the Pool` despite `6/6` `100%` coherence!).
5. **Văn Nhân Hưởng (`van_nhan_huong`, `w26`, `6.10` C, Spread `5.0`, `L−M4 = +4.25`):** `Lore 9.5` (recitation bell burst) vs `AB 4.5` (**Sub-Second Cooldown Math Failure**: only ONE `3.0s` Soul art with `-4% Scarred Meridians` → `6.24s > 6.0s` `Read Aloud` window, despite `0/0` dead mods!).

### Group B — Elo Cheese & Three-Axis Stature Splits (`GM` vs. `PoE/StS/AB`)
6. **Bao Nham Tỉnh (`bao_nham_tinh`, `w20`, `8.10` A, Spread `5.0`):** `Lore 8.5` + `PoE 9.0 / StS 9.0 / AB 9.5` vs **`GM 4.5`** — plain-geared Tier B grave-keeper hitting **`100.0%` (`2.55x` Trúc Cơ median, 32.6k Elo)** via `Verdant Cycle + Gourd Spout`, beating Kết Đan Sect Founders! *(Twin: `quyen_tieu_mach` `w20`, `98.6%` / `2.08x` non-fighter, `GM 3.5` vs `AB 7.0`.)*
7. **Địch Kinh Lâm (`dich_kinh_lam`, `w14`, `7.30` B, Spread `4.0`):** `Lore 6.5` + `PoE/StS/AB 8.5` vs **`GM 4.5`** — un-geared Kết Đan Stage-0 Tier B hitting **`99.5%` (`1.61x`, #29 Global)** via uncapped `Pine Wave + Hundred Echo` CDR loop.
8. **Hạ Phố Lan (`ha_pho_lan`, `w10`, `6.00` C) & Tạ Trúc Quân (`ta_truc_quan`, `w10`, `7.90` A):** `95.7%` (`1.87x`) with `0` Wood buffs on `Ageless Pine` + `446` stats (`AB 7.5` vs `Lore 5.0`); `ta_truc_quan` hits `99.7%` (`2.43x` Trúc Cơ).
9. **Hướng Vãn Chu (`huong_van_chu`, `w12`, `5.50` C, `BL 7 / solid`):** **`95.1%` (`1.85x`) Elo** off `haze-walk` while her 2/2 `Evening Ferry` set is **100% dead** (`PoE 4.0` caught it; Elo & coherence missed it).

### Group C — Spreadsheet Illusions (`0` Dead Mods, Broken Live Play) & Tag-System Traps
10. **Giải Vân Tiêu (`giai_van_tieu`, `w32`, `3.30` D `broken`, `BL 4 / partial`):** **`0/6` dead mods (`100%` coherence)** yet **ALL 4 Đạo Đồ notables + `Beast-bonded`** are 100% dead because `owned_beasts == []`!
11. **Phó Ám Hương (`pho_am_huong`, `w10`, `7.10` B, Spread `4.0`):** **`20/20` matched (`0` dead)** + `Lore 9.5` (`2/3` Plum quest hook), yet `Heart in the Jade Vessel` locks out all 4 damaging Ice swords (`32.8%` Elo, `AB 5.5`).
12. **Tiền Khổ Đằng (`tien_kho_dang`, `w24`, `5.30` C) & Chung Hồng Lô (`chung_hong_lo`, `w24`, `6.60` B):** **`17/17`** and **`11/11` matched mods (`0` dead!)**, yet `5s CD > 4s` poison-growth drought and self-clearing Bronze slows + 1-Burn-per-3s scarcity sink both to `26%–31%` Elo.
13. **Đới Huyền Nghiên (`doi_huyen_nghien`, `w24`, `3.90` D, `BL 4/5 partial`):** **Unscoped Dead-Tree Blindspot** — `5/5` notables stack `+52.5%` status duration & `+27.5%` curse effect on `0` curses / `0` Darkness, yet `scoped_mods_dead` only saw `1/5` (`80%` coherence)!
14. **Sầm Vãn Nương (`sam_van_nuong`, `w33`, `4.40` D `flawed`, `7/9` dead):** **Weapon-Family Tag Mismatch** — crisp bow-and-spear combo ruined because archery notables (`Taut String`, `Drawn Bow`, `Wolf-Tooth Arrow`) check `[kim]` while bow arts are `phys/-`.

### Group D — Small-Denominator False Traps, Partial Regalia, Artisans & Minimalists vs. Soup
15. **Ngu Lam Sơn (`ngu_lam_son`, `w19`, `#006`, `9.20` S) & Lâm Dã Hạc (`lam_da_hac`, `w21`, `#049`, `8.30` A):** Branded **`BL 5 / trap`** solely because small denominators (`2/4`, `3/8`) tripped `coherence < 65%`. *(Kills raw ratio-cliff gating forever!)*
16. **Cù Thúy Bách (`cu_thuy_bach`, `w14`, `#005`, `9.20` S) & Tiết Hàn Mai (`tiet_han_mai`, `w09`, `#066`, `8.10` A):** **Intentional `1/3` partial regalia** + minor dead mods / soft `Frost Seal` friction—proving rubrics must distinguish P1 soft friction from P0 hard traps.
17. **Khang Thiên Chùy (`khang_thien_chuy`, `w09`, `#067`, `8.10` A):** **Pure Artisan** spending `7` notables on crafting/refining + `0` Keystones while holding `1.02x` Kết Đan median.
18. **Cung Mặc Sương (`cung_mac_suong`, `w28`, `#003`, `9.30` S, `BL 4`):** **Single-Canon Masterpiece** (`4` arts, `16/16` mods, `92.8%` Elo)—proves even `aux >= 1` (`lv5_multi_tech`) is an inventory gate, not a quality gate!
19. **Minimalist Masterpieces (`2–3` Arts) — Hám Tàn Chung (`9.50` S, `3` arts), Viên Cô Yên (`8.70` A, `3` arts), Chúc Dư Âm (`8.30` A, **`2` arts** LK) vs. Starved 1-Art Skeletons (`kim_tich_phuc` `2.40`, `gia_chi_lo` `2.20`):** Proves the floor isn't "art count >= 4", it's **"closed damage + interaction loop (`>= 1` real win condition)"**!
20. **11–12 Art Soup (`manh_luu_ly` `6.30`, `luc_tien_phong` `3.90`, `BL 7`) vs. Earned Grand Elder Complexity (`quan_hoai_son` `8.70`, `le_tieu_hon` `8.40`):** Proves `>= 8` arts requires an explicit **non-dilution / zero self-interference proof**.

---

## 4. Roundtable Blueprint: Decoupled Multi-Axis Architecture & 5 Devil's Advocate Challenges

### 4.1 Core Architectural Proposal: Split Inventory (`build_depth`) from Quality (`Two-Axis + Stature` vs. `Three-Axis`)

All `502` builds prove one non-negotiable axiom: **never overload a single integer to measure both authoring inventory and build quality.** Split `assign_build_levels.py` v3 into:
1. **`build_depth (0–10)`:** Honest production-completeness tracker (stats, tree, named gear, Way, diagram) — explicitly labeled *"Authoring Depth, NOT Quality."*
2. **Build Quality Evaluation (Roundtable Choice: Option A vs. Option B):**

| Dimension | **Option A: Two-Axis + Status Badges** *(Recommended for Compendium & `assign_build_levels.py`)* | **Option B: Three-Axis Full Matrix** *(Recommended for Internal Balance QA Dashboard)* |
|---|---|---|
| **Axes** | **1. Fantasy & Identity (`0–10`)** (`Lore` + thematic coherence)<br>**2. Mechanical Craft & Pilotability (`0–10`)** (Loop closure, SNR elegance, zero P0 traps, UX 10s graspability, floor viability `>= 0.90x`)<br>**+ Explicit Badges:** `mimic` (`apex/high/solid/partial/trap`) + `stature` (`UNDERPOWERED / HONEST / HOT / OVERTUNED`) | **1. Fantasy & Identity (`0–10`)**<br>**2. Mechanical Craft & Pilotability (`0–10`)**<br>**3. Encounter & Progression Integrity (`0–10`)** (`GM` stature honesty, boss counterplay, non-clone uniqueness) |
| **On `bao_nham_tinh` (`2.55x`)** | `Fantasy 8.5 · Craft 9.0` + loud **`[OVERTUNED 2.55x]`** balance queue alert (blames engine, not the clean build loop). | `Fantasy 8.5 · Craft 9.2 · Progression 4.5` (explicitly surfaces GM's `4.5` alarm). |
| **On `co_ky_am` / `on_thu_dang`** | `Fantasy 8.5–9.5 · Craft 3.5–4.5` + **`[P0 TRAP]`** (`mimic: trap`). | `Fantasy 8.5–9.5 · Craft 3.5–4.5 · Progression 4.5–5.5` + `mimic: trap`. |
| **On `cung_mac_suong` (`BL 4`) & `ngu_lam_son` (`BL 5`)** | `Fantasy 9.5 · Craft 9.0–9.3` · **`mimic: apex`** (while `build_depth` honestly reports `4` / `7`!). | `Fantasy 9.5 · Craft 9.0–9.3 · Progression 9.0–9.5` · **`mimic: apex`**. |

---

### 4.2 Five Final Devil's Advocate Provocations for the 9-Chair Roundtable

1. **Challenge 1 — Kill the Compensating Average (`Lore − Mech4 = +0.903`, `r = 0.44–0.50` in S6):**  
   When `Lore` runs `+0.90` above `Mech4` (`+1.67` in S6) and `PoE/StS/AB` correlate at `r = 0.92–0.95` (triple-counting one mechanical vote), a simple 5-way average turns `co_ky_am` (`8.5` Lore / `3.0` PoE/AB), `on_thu_dang` (`9.5` / `4.0`), and `van_nhan_huong` (`9.5` / `4.5`) into misleading C/D mush. Will the Roundtable **permanently separate Fantasy from Mechanical Craft** and gate any combined headline tier (`S/A/B/C/D`) by **`min(Fantasy, Craft)`** + zero P0 traps?
2. **Challenge 2 — Exact P0 Severability Boundary (Ending Both False Traps and Silent Passes):**  
   Across `n = 502`, raw `coherence < 65%` falsely branded **`6` S/A builds** as `trap` (`ngu_lam_son` `9.20`, `thieu_thanh_dai` `8.60`, `lam_da_hac` `8.30`), while **`giai_van_tieu`** (`0/6` dead, 0 beasts), **`doi_huyen_nghien`** (`5/5` unscoped dead curse tree), **`doi_kim_truc`** (`0-c_art` echo), **`van_nhan_huong`** (`6.24s > 6.0s`), **`tien_kho_dang`** (`5s > 4s`), and **`huong_van_chu`** (`100%`-dead 2pc set at `95.1%` Elo) all escaped as `partial`/`solid`! Can we replace raw `coherence < 65%` with **two crisp rules**: (a) **Hard P0 Trap Cap (`mimic = trap`, Craft `<= 5.0`)** ONLY for verified structural bricks (`LINT-B01..B08`, `0`-damage bar, `0`-activation set/echo/companion/unscoped tree, `only_tag` strip `>= 1`, Keystone `closes` erasing invested stats), and (b) **W-Budget Weighted Deduction (No Trap Cap)** for `1–3` minor dead scoped mods on a working kit?
3. **Challenge 3 — Mandatory Live-Sim Activation Telemetry (`0`-Proc Detector):**  
   Static tag matching failed completely on `tien_kho_dang` (`17/17`), `chung_hong_lo` (`11/11`), `pho_am_huong` (`20/20`), `khuc_thanh_dien` (`21/21`), `doi_kim_truc` (`6/6`), `van_nhan_huong` (`0/0`), and `giai_van_tieu` (`0/6`). Will `@compiler-v2` and `@systems-synthesizer` back adding a **20-duel headless sim telemetry pass** inside `assign_build_levels.py` v3 that logs per-rule activation counts (`0` procs in 20 duels → automatic `DORMANT_RULE` flag; `>30%` OOM downtime → `OOM_LOCK` flag)?
4. **Challenge 4 — Goldilocks Loop Completeness Over Component Floors (Allowing 2–4 Art `apex` Builds Without Allowing 1-Art Stubs):**  
   `14/14` S-tiers sit inside `3–7` arts (`BL 4` `cung_mac_suong` `9.30` has 1 canon & 4 arts; `chuc_du_am` `8.30` has 2 arts!), while `kim_tich_phuc` (`2.40`) and `gia_chi_lo` (`2.20`) have 1 art and zero win condition. Should v3 replace `aux >= 1`, `mechanic_arts >= 4/6`, and `keystones >= 1/2` with **(a) Minimum Viable Loop (`>= 2` active arts with `>= 1` real damage/win-con producer)** and **(b) Progressive Bloat Burden (`>= 8` arts or `>= 2` Keystones require zero self-interference & non-dilution proof)**?
5. **Challenge 5 — Recalibrating Squad 1–6 Drift & Collinearity Before Validating v3 Weights:**  
   With `n = 502` complete, OLS proves **Squads 1, 5, and 6 share a tight baseline** (`S5 = -0.11`, `S6 = +0.04`), while **Squads 3–4 drifted `+0.50` / `+0.62` upward** (`+0.76 / +1.02` in Kết Đan) and **Squad 1 compressed its ceiling (`0` S-tiers)**. Before measuring v3's correlation against our `502`-build ground truth, should we validate v3 separately against **(a) de-collinearized advisor axes (`Lore`, `GM`, `Mech3-mean`)**, and **(b) squad-demeaned / anchor-recalibrated residuals** (re-benchmarking `15–20` cross-squad anchors like `quan_hoai_son`, `thai_le_tuyet`, `yen_boi_ngoc`, `ham_tan_chung`, `ngu_lam_son`, `cung_mac_suong`, `chuc_du_am`) so Squad 3–4 generosity and Squad 1 ceiling compression never distort our v3 thresholds?

---

*Final `n = 502` Calibration Audit complete (`w01–w34`, Squads 1–6, `2,510` reviews). Ready for the 9-Chair Scoring-System Redesign Roundtable.*
