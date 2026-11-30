# Locked Ruling A4 (Option B) — Genuine Hóa Thần (R4) Combat Scaling Buff & Truthful Calibration

- **Date:** 2026-11-30
- **Ruling:** User Ruling Option B (Phase C Milestone 0 — Track 3 Lane C)
- **Active `combat_rankings.json` `data_version`:** `a66febe64e386d70`
- **Active `cast_ratings.json` `asset_digest`:** `d342e015864dcedc` (`1,748` living authored cast + `21` living authored spirit beasts = `1,769` entries, `0` clipping)
- **Status:** PASS — all dual-engine, parity, ranking, cast-rating, registry, and tribulation verification gates green.

---

## 1. Root-Cause Diagnosis: Why Real Hóa Thần (R4) Compressed vs. Nguyên Anh (R3)

Diagnostic inspection of real compiled R0–R4 fighters in seed `101` (plus generated R4 NPCs across seeds `101–105`) identified four compounding ceilings that hit at Nguyên Anh (R3) and flattened real R3 → R4 combat growth:

1. **Gear count & grade saturation:** `npc_builds.artifacts_max = 3` caps at Kết Đan (R2), and `roll_grade(rng, min(1 + realm_index, 4))` caps at `grade = 4` (`cuc`) at Nguyên Anh (R3). Authored R4 cast (`thoi_khinh_hong`, `mac_quy_khu`) each wear 1 utility/necklace piece (`atk = 0`), leaving real R4 `L3 = 66.0–93.1` — *lower* than R3 median `L3 = 138.0` and less than half of top R3 (`cu_thuy_bach 185.8`, `le_tieu_hon 210.0`).
2. **Technique tier saturation:** `cong_phap` tier caps at tier `3` by R3, so `tech_power` barely rises from R3 (`~2.1`) to R4 (`~2.2`).
3. **`L1` hard cap (`+400`) saturation:** Top R3 fighters already sit near or past `l1_soft` (`+200`, slope `0.5`) and `cap_1 = 400` (`le_tieu_hon` sum `556.8`, `cu_thuy_bach` `425.1`), so R4's extra Đạo Đồ points (`~495` vs. R3 `~305`; `mac_quy_khu` raw `L1` `936.6`, `thoi_khinh_hong` `608.5`) clipped into `cap_1 = 400` with zero incremental damage.
4. **Engine realm scaling deceleration:** `combat_engine.json` `U[r]` rose by a flat `×2.5119` (`100.0 → 251.19`) while `K.realm_def[r]` slowed from `×1.345` (R2→R3) to `×1.216` (R3→R4). Meanwhile R4 fatigue (`0.5 · U[4] · d_4 · n²`) was `3.05×` harsher than R3 fatigue, causing lower-`n_body` generated R4s (`Doãn Tùng`, `n_body = 3.31`) to die to their own R4 fatigue against tanky R3s (`cu_thuy_bach`, `n_body = 12.57`).

### Real 1v1 Combat Before Buff (`U[4] = 251.19`, 40 seeds alternating sides)

| R4 Fighter | vs. `cu_thuy_bach` (R3 #1) | vs. `le_tieu_hon` (R3 #3) | vs. `nhiep_co_tan` (R3 #2) |
|---|---|---|---|
| `thoi_khinh_hong` (authored R4) | 100.0% | **25.0% (LOSS!)** | 100.0% |
| `mac_quy_khu` (authored R4) | 100.0% | 100.0% | 100.0% |
| `GEN:Doãn Tùng` (seed 101 R4) | **0.0%** | **0.0%** | **0.0%** |

---

## 2. Option B Real Hóa Thần (R4) Combat Scaling Buff (Dual-Engine Parity)

Applied a clean, data-driven `×7.0` Deity Transformation ascension factor in the single shared engine constants file [`assets/data/combat_engine.json`](../../../assets/data/combat_engine.json) (loaded identically by Python `engine.py` and GDScript `CombatConstants`, ADR-0001):

| Constant (`combat_engine.json`) | Before (`HEAD`) | After (Option B) | Ratio | Effect |
|---|---:|---:|---:|---|
| `U[4]` (Hóa Thần fight unit) | `251.19` | **`1758.33`** | `×7.00` | Scales real R4 hit damage, ticks, heals, HP, linh lực, and fatigue uniformly for all players, cast, and generated R4s |
| `BLOCK_UNIT[4]` (Hóa Thần block unit) | `6.883` | **`48.181`** | `×7.00` | Preserves exact `BLOCK_UNIT[4] / U[4]` ratio so all same-realm R4-vs-R4 fight pacing, ward drain, and mirror duration remain 100% invariant |

- **Zero GDScript hardcoding**, **zero `cultivation_realms.json` mutation**, **zero non-R4 parity fixture changes** (`46/46` exact parity fixtures byte-identical).

### Real 1v1 Combat After Buff (`U[4] = 1758.33`, 10–20 seeds alternating sides)

| R4 Fighter | vs. `cu_thuy_bach` (R3 #1) | vs. `le_tieu_hon` (R3 #3) | vs. `nhiep_co_tan` (R3 #2) |
|---|---|---|---|
| `thoi_khinh_hong` (authored R4) | **100%** (9 s) | **100%** (5 s) | **100%** (5 s) |
| `mac_quy_khu` (authored R4) | **100%** (7 s) | **100%** (3 s) | **100%** (3 s) |
| `GEN:Thượng Quan Hiên` (seed 104, `kiem_tu`) | **100%** (3 s) | **100%** (1 s) | **100%** (1 s) |
| `GEN:Thẩm Viễn` (seed 102, `tan_tu`) | **100%** (74 s) | **100%** (5 s) | **100%** (65 s) |
| `GEN:Doãn Tùng` (seed 101, stg 0 `dan_su`, Phàm bell) | 30% (54 s) | **100%** (5 s) | **100%** (8 s) |

---

## 3. Truthful `POST_DAO_DO_TYPICAL[4]` & Reference Fighter Mirror Check

In [`tools/design/combat_sim/export_reference_fighters.py`](../../../tools/design/combat_sim/export_reference_fighters.py), replaced the cancelled attempt's inflated synthetic R4 (`M = 320.52`, `n_body = 30.47`) with a truthful real-median post-Đạo-Đồ Hóa Thần profile (`POST_DAO_DO_TYPICAL[4]`):

| Metric | `HEAD` (2026-11-28) | Cancelled Synthetic Attempt | **Option B (Truthful Real-Median R4)** | Real R4 Cohort Range (Authored + Seeds 101–105) |
|---|---:|---:|---:|---|
| `POST_DAO_DO_TYPICAL[4]` `pool_mult` | `13.00` | `28.00` (inflated) | **`6.50`** | `n_body` `3.11–13.01` (mean `5.99`, median `4.45`) |
| Compiled `M` (static) | `144.45` | `320.52` | **`77.42`** | Effective `M` w/ `L1`+`L5`+arts+speed |
| Compiled `n_body` / `n_qi` | `14.15 / 13.69` | `30.47 / 29.48` | **`7.07 / 6.84`** | `n_body 3.11–13.01`, `n_qi 3.34–8.08` |
| Compiled `ward_pts` / `block` | `1347.5 / 249.6` | `1347.5 / 537.6` | **`922.9 / 124.8`** | `ward 245–600`, `block 20–57` |
| `t6_typical_mirror_r4` (1,000 seeds) | `54.9 s` | `53.91 s` | **`37.83 s`** (`A 0.490 / B 0.494`) | Target: `30.0–60.0 s` |

All 5 synced `t6_typical_mirror_r0..r4` fixtures pass `combat_parity_test.gd` cleanly inside `30.0–60.0 s`:
`R0 34.17 s` · `R1 39.05 s` · `R2 47.22 s` · `R3 51.42 s` · `R4 37.83 s`.

---

## 4. `combat_rankings.json` Calibration (Before vs. After)

Recalibrated via `python -I tools/design/combat_sim/export_rankings_calibration.py --workers 8`:

| Metric | `HEAD` (2026-11-28) | **Option B (2026-11-30)** |
|---|---|---|
| `schema_version` | `1` | **`1`** |
| `data_version` | `6c829cf0107774f4` | **`a66febe64e386d70`** |
| `health_elo` | `2088.614` | **`2123.349`** |
| Anchors `A_0 .. A_4` | `[1000.0, 21324.495, 43303.673, 65475.097, 79232.577]` | **`[1000.0, 21324.495, 43303.673, 65475.097, 87646.024]`** |
| Realm steps `ΔA` | `20,324.5 / 21,979.2 / 22,171.4 / 13,757.5` (`-38%` drop!) | **`20,324.5 / 21,979.2 / 22,171.4 / 22,170.9`** (`0.5` Elo match to R2→R3!) |
| R4 ladder span (`-256..+256`) | `57,800..99,162` | **`64,269.8 .. 109,813.1`** (avg rung gap `88.95` Elo) |
| Rung saturation errors | `0 / 2,560` | **`0 / 2,560`** |

---

## 5. Live Cast & Generated R3 / R4 Elo Distributions (`cast_ratings.json` + Seeds 101–105)

Regenerated `assets/data/cast_ratings.json` (`1,748` cast + `21` beasts = `1,769` entries, `68,424` fights, `0` off-top clipping across all 5 realms):

| Realm / Cohort | Count | Min Elo | Median Elo | Max Elo | Ladder Cap | Off-Top Clipping |
|---|---:|---:|---:|---:|---:|---:|
| R0 Luyện Khí (cast) | 925 | `-19,918.9` | `-10,016.4` | `1,859.8` | `28,283.4` | `0` |
| R1 Trúc Cơ (cast) | 639 | `-3,539.3` | `7,703.5` | `30,905.1` | `49,067.4` | `0` |
| R2 Kết Đan (cast) | 176 | `18,973.6` | `34,937.2` | `60,508.6` | `69,780.5` | `0` |
| **R3 Nguyên Anh (cast)** | **27** | **`50,498.2`** | **`59,859.2`** | **`84,751.1`** (`cu_thuy_bach`) | `88,866.6` | **`0`** |
| **R4 Hóa Thần (authored cast)** | **2** | **`102,487.8`** (`mac_quy_khu`) | **`105,851.2`** | **`105,851.2`** (`thoi_khinh_hong`) | `109,813.1` | **`0`** |

### Key R3 vs. R4 Elo Comparison (Authored + Generated Seeds 101–105)

| Fighter | Realm / Origin | Cancelled Attempt Elo | **Option B Elo** | R4 Rung `k` | Gap vs. Top R3 (`cu_thuy_bach` 84,751.1) |
|---|---|---:|---:|---:|---:|
| `thoi_khinh_hong` | R4 Authored (stg 1) | `91,517.3` | **`105,851.2`** | `+207` | **`+21,100.1`** |
| `mac_quy_khu` | R4 Authored (stg 2) | `87,707.7` | **`102,487.8`** | `+169` | **`+17,736.7`** |
| `Thẩm Viễn` (seed 102) | R4 Generated (stg 2 `tan_tu`) | `78,109.1` | **`90,553.6`** | `+33` | **`+5,802.5`** |
| `Lục Tử Yên` (seed 103) | R4 Generated (stg 2 `linh_thuc_su`) | `77,918.2` | **`90,260.2`** | `+29` | **`+5,509.1`** |
| `Bạch Khinh Vũ` (seed 105) | R4 Generated (stg 0 `linh_thuc_su`) | `77,918.2` | **`89,667.1`** | `+21` | **`+4,916.0`** |
| `Thượng Quan Hiên` (seed 104) | R4 Generated (stg 1 `kiem_tu`) | `75,383.9` | **`89,008.9`** | `+15` | **`+4,257.8`** |
| **`A_4` (R4 Typical Anchor)** | **R4 Reference** | `85,837.2` | **`87,646.0`** | `0` | **`+2,894.9`** |
| `cu_thuy_bach` | R3 Authored #1 (stg 2 `the_tu`) | `84,751.1` | **`84,751.1`** | — | `0.0` |
| `Doãn Tùng` (seed 101) | R4 Generated (stg 0 `dan_su`, Phàm bell) | `68,474.5` (`k=-231`) | **`79,224.3`** | `-91` | `-5,526.8` (`+19,365` over R3 med; `+10,701` over R3 #2) |
| `nhiep_co_tan` | R3 Authored #2 (stg 0 `the_tu`) | `68,523.1` | **`68,523.1`** | — | `-16,228.0` |
| `le_tieu_hon` | R3 Authored #3 (stg 1 `phap_tu`) | `66,879.6` | **`66,879.6`** | — | `-17,871.5` |
| **R3 Cast Median** | **R3 Authored (n=27)** | `59,859.2` | **`59,859.2`** | — | `-24,891.9` |

- **Median generated R4** (`89,667.1`, `k = +21`) sits `+2,021` Elo above `A_4` (`87,646.0`), `+4,916` Elo above top R3 `cu_thuy_bach`, and `+29,808` Elo above R3 median.
- **Authored R4** (`102.5k–105.9k`) sit `+17.7k–21.1k` Elo above top R3 (`84.8k`) with `3,962` Elo headroom below the R4 ladder cap (`109,813.1`).

---

## 6. Heavenly Tribulation (`nguyen_anh_to_hoa_than`) Recalibration & Lint

Because tribulation bosses compile at `dest_realm = 4` (`hoa_than`), scaling `U[4]` and `BLOCK_UNIT[4]` by `×7.0` required scaling the 6 starter boss `build` blocks in [`assets/data/tribulation_bosses.json`](../../../assets/data/tribulation_bosses.json) by `1/7` in effective layers (`M`), `n_body`, `n_qi`, and `block` (preserving exact `off_estimate`, `ehp_estimate`, `r_b in [0.10, 0.35]`, `pool_ramp = 1.5`, `m_cap = 10.0`, `tempered_buff_w = 60.0`):

- **`TribulationRules.validate(gd)`:** **`0` errors**
- **`TribulationHarness.measure()` (`N = 2,000` per reference build):**
  - `base` (`typical-r3`): `p_t_hat = 0.4845` (`se = 0.0112`, `by_kind = {soul: 678, body: 302, qi: 51}`, `by_wave = {1: 13, 2: 329, 3: 689}`)
  - `edge1` (`top_end-r3`): `p_t_hat = 0.8655` (`se = 0.0076`, `by_kind = {soul: 239, qi: 16, body: 14}`, `by_wave = {2: 64, 3: 205}`)
  - `edge2` (`top_end_the_tu-r3`): `p_t_hat = 0.9160` (`se = 0.0062`, `by_kind = {soul: 168}`, `by_wave = {2: 12, 3: 156}`)
- **`TribulationHarness.evaluate_targets()`:** **`PASS`**
  - `edge_mean = 0.8908` (target `0.90 ± 0.03`)
  - `edge_min = 0.8655` (target `>= 0.80`)
  - `base_mean = 0.4845` (target `0.50 ± 0.05`)
  - `roll_target(edge_mean) = 0.2245`

Test fixture `_weak_boss` in [`tests/integration/tribulation/tribulation_combat_test.gd`](../../../tests/integration/tribulation/tribulation_combat_test.gd) was correspondingly scaled by `1/7` (`layers [0,0,0,0,0]`, `n_body 0.06`, `n_qi 0.08`, `block 0.7`) so wave-1 vitality-floor carry-over tests run under `U[4] = 1758.33`.

---

## 7. Verification Gate Summary

| Check | Command | Result |
|---|---|---|
| Python combat engine unit suite | `python -I tools/design/combat_sim/test_engine.py` | **PASS** (`0 failed`) |
| Python GDD constant & sim selftest | `python -I tools/design/combat_sim/fight.py --selftest` | **PASS** (`constants_verified all`, `selftest passed`) |
| Reference fighter drift check | `python -I tools/design/combat_sim/export_reference_fighters.py --check` | **PASS** (`6/6 same`) |
| Parity exact fixtures drift check | `python -I tools/design/combat_sim/parity_export.py --check --quick` | **PASS** (`46/46 same`) |
| Entity registry validation | `bash .agents/scripts/registry.sh validate` | **PASS** (`0` errors, `674` entities) |
| Cast ratings integrity check | `export_cast_ratings.gd --check` | **PASS** (`1,769/1,769`, `data_version=a66febe64e386d70`, `asset_digest=d342e015864dcedc`) |
| Live worldgen probe (seed 101) | `export_cast_ratings.gd --probe-seed=101` | **PASS** (`0/2` R4 clip, `0/27` R3 clip, `thoi_khinh_hong 105,851.2 > mac_quy_khu 102,487.8`) |
| Targeted parallel GdUnit4 suite | `ONLY="tests/unit/ranking tests/unit/tribulation tests/integration/tribulation tests/parity tests/unit/core/data_registry_test.gd tests/unit/core/game_data_test.gd tests/unit/character/character_stats_test.gd" SPLIT=1 JOBS=6 bash tools/run-tests-parallel.sh` | **PASS** (`23/23` processes, `188/188` test cases, `0` errors, `0` failures) |
