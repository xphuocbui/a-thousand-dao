# Lower-Realm NPC Breakthrough & Growth Path — Post-Fix Audit (2026-12-10)

> **Scope:** Full Before-vs-After verification of Fixes #1–#6 across the exact same **366** lower-realm living cast characters (`11` LK/TC Heroines, all `266` Tier-A/B LK/TC cast, and the deterministic `100`-character stratified Tier-C sample of `50` LK + `50` TC), run with headless Godot 4.7.1 (`tools/qa/audit_npc_breakthrough_growth.gd`, `seed = 0`, zero random cultivators, wall-clock tree budget disabled) and scored with the identical `v3.1` linter & scorer (`lint_compiled_builds.py` + `assign_build_levels.py`, anchored to native realm/stage peer Elo distributions).
> **Preserved Pre-Fix Baselines:** `production/qa/npc-breakthrough-growth-audit-2026-12-10.md`, `production/qa/npc_breakthrough_growth_before_snapshots.json` (and intact `npc_breakthrough_growth_snapshots.json`), `production/qa/npc_breakthrough_growth_before_analysis.json` (and intact `npc_breakthrough_growth_analysis.json`).
> **Post-Fix Artifacts:** `production/qa/npc_breakthrough_growth_post_fix_snapshots.json`, `production/qa/npc_breakthrough_growth_post_fix_analysis.json`.
> **Verification Hotfix Included:** Fixed a frozen-array runtime error discovered during the post-fix audit run at `src/gameplay/build/build_generator.gd:4868` (`raw_bases = []` before appending fallback artifact bases when an archetype's `artifact_bases` array from frozen `GameData` is empty).

---

## 1. Executive Before-vs-After Summary

Fixes #1–#6 eliminated **100%** of greedy unauthored Keystones (`116 → 0`), **100%** of unwanted authored `main_tech` overwrites (`277 → 0`), **100%** of `canonical_dao` losses (`0/28 → 28/28`), **100%** of hard combat compile crashes (`ta_thanh_loan: CRASH → 53,045 Elo`), **100%** of Natal hijacks on characters owning a Natal-eligible named relic (`56 → 14` total, where all 14 remaining own only non-Natal-eligible `ring`/`necklace` accessories), and reduced **P0 lint traps by 92.5%–94.6%** across all snapshots (**0.0% P0 across all 11 Heroines** at `Live Y0`, `+1`, and `+2`).

### 1.1 Headline Invariants (All 366 Audited Cast)

| Invariant | Before (`+2` / Final) | After (`+2` / Final) | Delta |
|---|---:|---:|---:|
| **Hard Compile Crashes (`ta_thanh_loan`)** | **1** (CRASH) | **0** (`53,045.0` Elo) | **−100.0%** |
| **`canonical_dao` Preserved (`n = 28`)** | **0 / 28 (0.0%)** (`19` wrong, `9` none) | **28 / 28 (100.0%)** (`28/28` at KD & Final) | **+100.0pp** |
| **Greedy Unauthored Keystones Taken** | **116 (31.7%)** (`7` Y0, `105` `+1`) | **0 (0.0%)** (`0` Y0, `0` `+1`, `0` `+2`) | **−100.0%** |
| **Authored `main_tech` Overwritten** | **277 (75.7%)** (`27` `+1`) | **0 (0.0%)** (`0` `+1`, `0` `+2`) | **−100.0%** |
| **Named / Unique / Ward Gear Lost** | `0 / 0 / 0` | **`0 / 0 / 0`** | Preserved |
| **Natal Attuned to Named Relic (`+2`)** | `66 / 366` (`300` vanilla) | **`108 / 366`** (`258` vanilla) | **+42 relics** |
| **Natal Vanilla-Hijacked Despite Named Relic** | **56** (`2` Heroines) | **14** *(0 Natal-eligible; all 14 `ring`/`necklace` only)* | **−75.0% (0 eligible)** |
| **All-Mod-Nodes Check (`small` incl.) P0 Chars** | `67` (Y0) / `102` (`+2`) | **`14` (Y0) / `11` (`+2`)** | **−89.2% at `+2`** |
| **All-Mod-Nodes Mean Dead Scoped Mods** | `3.45` (Y0) / `8.64` (`+2`) | **`0.43` (Y0) / `0.66` (`+2`)** | **−92.4% at `+2`** |

### 1.2 Cohort-by-Cohort Before-vs-After Table (`Live Y0`, `+1` Realm, `+2` Realms)

> Primary table evaluates allocated `notable + keystone` nodes (100% apples-to-apples with `world_history.json` `tree.targets` and the pre-fix audit).

| Cohort (`n`) | Snapshot | Phase | P0 Chars (%) | P1 Chars (%) | Mean Craft (Med) | Mean Elo % | `apex` | `high` | `solid` | `partial` | `trap` | Greedy KS | `main` Over |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **All Audited (`366`)** | **Live Y0** | Before | 53 (14.5%) | 129 (35.2%) | 6.89 (7.03) | 65.3% | 61 | 118 | 76 | 47 | 64 | 7 | 0 |
| | | **After** | **4 (1.1%)** | **51 (13.9%)** | **7.42 (7.57)** | **65.2%** | **84** | **146** | **71** | **49** | **16** | **0** | **0** |
| | **`+1` Realm** | Before | 77 (21.0%) | 206 (56.3%) | 6.10 (5.83) | 37.6% | 35 | 61 | 58 | 77 | 135 | 105 | 27 |
| | | **After** | **5 (1.4%)** | **72 (19.7%)** | **6.97 (7.00)** | **39.4%** | **54** | **108** | **60** | **94** | **50** | **0** | **0** |
| | **`+2` Realms** | Before | 93 (25.4%) | 279 (76.2%) | 5.21 (4.80) | 17.1% | 11 | 32 | 57 | 84 | 182 | 116 | 277 |
| | | **After** | **5 (1.4%)** | **97 (26.5%)** | **6.39 (6.29)** | **19.5%** | **30** | **74** | **76** | **93** | **93** | **0** | **0** |
| **Cohort 1: Heroines (`11`)** | **Live Y0** | Before | 2 (18.2%) | 1 (9.1%) | 8.23 (8.99) | 91.0% | 6 | 3 | 0 | 0 | 2 | 2 | 0 |
| | | **After** | **0 (0.0%)** | **1 (9.1%)** | **9.09 (9.00)** | **91.2%** | **9** | **2** | **0** | **0** | **0** | **0** | **0** |
| | **`+1` Realm** | Before | 2 (18.2%) | 4 (36.4%) | 7.39 (8.01) | 59.8% | 4 | 3 | 1 | 0 | 3 | 5 | 0 |
| | | **After** | **0 (0.0%)** | **3 (27.3%)** | **8.48 (8.52)** | **64.3%** | **8** | **1** | **0** | **1** | **1** | **0** | **0** |
| | **`+2` Realms** | Before | 1 (9.1%) | 7 (63.6%) | 6.56 (6.63) | 29.7% | 3 | 2 | 0 | 1 | 5 | 6 | 3 |
| | | **After** | **0 (0.0%)** | **4 (36.4%)** | **7.75 (7.42)** | **39.8%** | **5** | **0** | **1** | **1** | **4** | **0** | **0** |
| **Cohort 2: Tier-A/B (`266`)** | **Live Y0** | Before | 42 (15.8%) | 99 (37.2%) | 7.15 (7.36) | 70.5% | 59 | 90 | 49 | 24 | 44 | 5 | 0 |
| | | **After** | **4 (1.5%)** | **42 (15.8%)** | **7.75 (7.86)** | **70.5%** | **81** | **111** | **42** | **25** | **7** | **0** | **0** |
| | **`+1` Realm** | Before | 57 (21.4%) | 152 (57.1%) | 6.23 (6.10) | 39.7% | 30 | 48 | 43 | 47 | 98 | 74 | 25 |
| | | **After** | **4 (1.5%)** | **58 (21.8%)** | **7.15 (7.20)** | **40.8%** | **45** | **87** | **38** | **63** | **33** | **0** | **0** |
| | **`+2` Realms** | Before | 75 (28.2%) | 201 (75.6%) | 5.42 (4.80) | 19.5% | 8 | 31 | 43 | 54 | 130 | 81 | 197 |
| | | **After** | **4 (1.5%)** | **75 (28.2%)** | **6.57 (6.44)** | **21.5%** | **25** | **61** | **60** | **62** | **58** | **0** | **0** |
| **Cohort 3: Tier-C (`100`)** | **Live Y0** | Before | 11 (11.0%) | 30 (30.0%) | 6.19 (6.17) | 51.5% | 2 | 28 | 27 | 23 | 20 | 2 | 0 |
| | | **After** | **0 (0.0%)** | **9 (9.0%)** | **6.54 (6.58)** | **51.1%** | **3** | **35** | **29** | **24** | **9** | **0** | **0** |
| | **`+1` Realm** | Before | 20 (20.0%) | 54 (54.0%) | 5.75 (5.46) | 32.1% | 5 | 13 | 15 | 30 | 37 | 31 | 2 |
| | | **After** | **1 (1.0%)** | **14 (14.0%)** | **6.50 (6.36)** | **35.5%** | **9** | **21** | **22** | **31** | **17** | **0** | **0** |
| | **`+2` Realms** | Before | 18 (18.0%) | 78 (78.0%) | 4.66 (4.39) | 10.7% | 3 | 1 | 14 | 30 | 52 | 35 | 80 |
| | | **After** | **1 (1.0%)** | **22 (22.0%)** | **5.92 (5.92)** | **14.3%** | **5** | **13** | **16** | **31** | **35** | **0** | **0** |
| **Start LK → TC → KD (`88`)** | **`+2` Realms** | Before | 18 (20.5%) | 55 (62.5%) | 4.91 (4.49) | 17.0% | 6 | 3 | 5 | 23 | 51 | 36 | 51 |
| | | **After** | **1 (1.1%)** | **19 (21.6%)** | **6.07 (5.92)** | **23.5%** | **9** | **13** | **9** | **24** | **33** | **0** | **0** |
| **Start TC → KD → NA (`278`)** | **`+2` Realms** | Before | 75 (27.0%) | 224 (80.6%) | 5.31 (4.80) | 17.1% | 5 | 29 | 52 | 61 | 131 | 80 | 226 |
| | | **After** | **4 (1.4%)** | **78 (28.1%)** | **6.49 (6.36)** | **18.2%** | **21** | **61** | **67** | **69** | **60** | **0** | **0** |

*(Reference Authored Y0 baseline on refreshed `cast_ratings.json`: All 366 = `0` P0, `0` P1, Mean Craft `7.49` (med `7.62`), Mean Elo `65.2%`, `84/151/67/51/13`; Heroines = `0` P0, `0` P1, Mean Craft `9.30` (med `9.44`), Mean Elo `91.2%`, `11/11` `apex`.)*

---

## 2. Per-Rule `LINT-B*` Before-vs-After Breakdown (All 366)

| Rule ID | Severity | Before Y0 → `+1` → `+2` | After Y0 → `+1` → `+2` | `+2` Delta | Status / Notes |
|---|---|---:|---:|---:|---|
| **`LINT-B01`** | P0 | `0 → 0 → 0` | **`0 → 0 → 0`** | `0` | Clean (0 `only_tag` strips) |
| **`LINT-B02`** | P0 | `3 → 16 → 17` | **`3 → 3 → 3`** | **−14 (−82.4%)** | Only 3 authored-`Keen Edge` chars still pick `+block` notables |
| **`LINT-B03`** | P0 | `1 → 12 → 10` | **`0 → 0 → 0`** | **−10 (−100%)** | Eliminated (0 greedy keystones) |
| **`LINT-B04`** | P0 | `0 → 0 → 4` | **`0 → 0 → 0`** | **−4 (−100%)** | Eliminated (0 `main_tech` overwrites) |
| **`LINT-B06`** | P0 | `0 → 0 → 1` | **`0 → 0 → 0`** | **−1 (−100%)** | Eliminated (`tan_dao_anh` keeps `cloud-in-the-pool`) |
| **`LINT-B07`** | P0 | `0 → 0 → 0` | **`0 → 0 → 0`** | `0` | Clean (root-gate check in `_unlock_aux`) |
| **`LINT-B08`** | P0 | `9 → 14 → 31` | **`0 → 0 → 0`** | **−31 (−100%)** | Eliminated (0 phantom companion notables!) |
| **`LINT-B10`** | P0 | `31 → 16 → 16` | **`1 → 1 → 1`** | **−15 (−93.8%)** | Only 1 `straw-sandal-step-primer` 0-damage build (`dinh_tieu_chu`) |
| **`LINT-B17`** | P0 | `0 → 13 → 4` | **`0 → 0 → 0`** | **−4 (−100%)** | Eliminated (`13 → 0` at `+1`!) |
| **`LINT-B19`** | P0 | `13 → 18 → 27` | **`0 → 1 → 1`** | **−26 (−96.3%)** | Only 1 residual (`cu_van_ly` `+12% healing_pct`) |
| **`LINT-B20`** | P0 | `0 → 0 → 0` | **`0 → 0 → 0`** | `0` | Clean (`mao`/`cham` homograph guard active) |
| **`LINT-B03`** | P1 | `0 → 16 → 21` | **`0 → 0 → 0`** | **−21 (−100%)** | Eliminated |
| **`LINT-B10`** | P1 | `114 → 185 → 263` | **`40 → 56 → 75`** | **−188 (−71.5%)** | Residual 1–2 tangential scoped mods on multi-stat notables |
| **`LINT-B12`** | P1 | `0 → 1 → 1` | **`0 → 0 → 0`** | **−1 (−100%)** | Eliminated (stance check active) |
| **`LINT-B13`** | P1 | `0 → 1 → 2` | **`0 → 1 → 1`** | **−1 (−50.0%)** | Empty node `tree:2905` in `dao_do_map.json` (`chuc_hieu_nghi`) |
| **`LINT-B14`** | P1 | `16 → 25 → 42` | **`0 → 12 → 30`** | **−12 (−28.6%)** | `0` at Live Y0; late-tree `reserve_eff_pct` notables at `+1`/`+2` |
| **`LINT-B23`** | P1 | `19 → 28 → 29` | **`11 → 5 → 5`** | **−24 (−82.8%)** | 5 zero-damage elemental art builds (`ha_tinh_can`, `hac_dan_thach`, etc.) |

---

## 3. All 11 LK/TC Heroines — Before vs. After (`+2` Realms)

**11 / 11 Heroines** now have **`0` P0 traps**, **`0` greedy unauthored Keystones**, **`0` `main_tech` overwrites**, **`11 / 11` exact `canonical_dao` preservation**, and **`10 / 10` Natal-eligible signature relics attuned** (`do_thanh_tieu`'s only named item is a `necklace` pendant, which is not a Natal-eligible slot).

| Heroine (`key`, Start) | Before `+2` (Tier, Craft, Elo%) | After `+2` (Tier, Craft, Elo%) | Dao Way (`Before → After`) | Natal (`Before → After`) | Remaining Issues (After `+2`) |
|---|---|---|---|---|---|
| **Bạch Ngưng Lộ** (`bach_ngung_lo`, LK s2) | `apex` (8.85, 91%) | **`apex` (8.71, 60%)** | `tuoc_doat` → **`suong`** ✅ | `vanilla:an` → **`s2c-d2-celadon-steam-bowl`** ✅ | Clean (0 P0, 0 P1) |
| **Đỗ Thanh Tiêu** (`do_thanh_tieu`, LK s1) | `apex` (8.98, 79%) | **`apex` (8.65, 87%)** | `bich_thuy` → **`dan`** ✅ | `vanilla:ho_lo` → `vanilla:ho_lo` *(pendant is `necklace`)* | Clean (0 P0, 0 P1) |
| **Hứa Thải Điệp** (`hua_thai_diep`, TC s2) | `apex` (9.30, 69%) | **`apex` (9.54, 85%)** | `tuoc_doat` → **`y_med`** ✅ | `s2c-d2-lingzhi-butterfly-gourd` → **same** ✅ | Clean (0 P0, 0 P1) |
| **Liễu Bình Lan** (`lieu_binh_lan`, TC s2) | `trap` (3.98, 2%) | **`apex` (8.84, 54%)** 🚀 | `tan_parasol` → **`bich_thuy`** ✅ | `s2c-d2-duckweed-lotus-blade` → **same** ✅ | Clean (0 P0, 0 P1; **+4.86 Craft, +52pp Elo%!**) |
| **Lý Hồng Sa** (`ly_hong_sa`, TC s2) | `high` (7.04, 31%) | **`apex` (8.52, 85%)** 🚀 | `trao` → **`thu`** ✅ | `vanilla:ho_lo` → **`s2c-d2-crimson-oasis-bell`** ✅ | 1 minor P1 (`B10`: 2 dead mods); **+1.48 Craft, +54pp Elo%!** |
| **Triệu Xích Hà** (`trieu_xich_ha`, LK s2) | `high` (7.00, 41%) | **`solid` (6.43, 41%)** | *NONE* → **`kiem`** ✅ | `s2c-d2-dusk-marker-blade` → **same** ✅ | Clean (0 P0, 0 P1; kept `red-sun-scripture`, `t0` blade limits KD Elo) |
| **Ninh Dạ Đăng** (`ninh_da_dang`, LK s2) | `trap` (5.81, 6%) | **`partial` (7.28, 16%)** | *NONE* → **`tam_dang`** ✅ | `vanilla:cham` → **`s2c-d2-wreck-oil-ferry-lantern`** ✅ | Clean (0 P0, 0 P1; **+1.47 Craft**, escaped `trap`, `t0` lantern lags KD) |
| **Thẩm Chiếu Ảnh** (`tham_chieu_anh`, TC s0) | `trap` (4.53, 2%) | **`trap` (7.42, 0%)** | `ho_phach` → **`nhat_thuc`** ✅ | `s2a-a12-sun-stele-sanctuary-shield` → **same** ✅ | 0 P0, 0 P1 (**+2.89 Craft**); `trap` solely from `severe_elo_collapse` (stale `t1` gear at NA s0) |
| **Vương Kim Tri** (`vuong_kim_tri`, LK s2) | `trap` (6.63, 2%) | **`trap` (6.77, 7%)** | `tan_parasol` → **`tu_bao`** ✅ | `s2c-d2-shadow-ledger-brush` → **same** ✅ | 1 minor P1 (`B10`: 1 mod); `trap` solely from `severe_elo_collapse` (stale `t0` brush at KD s0) |
| **Yến Thính Đăng** (`yen_thinh_dang`, TC s2) | `trap` (4.73, 2%, P0=1) | **`trap` (6.58, 2%)** | `am` → **`chiem_omen`** ✅ | `vanilla:cham` → **`s2c-d1-black-lacquer-skiff-lantern`** ✅ | 0 P0 (**+1.85 Craft**), 1 P1 (`B14`: `+10% reserve_eff_pct`); `trap` solely from stale `t1` gear Elo at NA s0 |
| **Kim Ngọc Khê** (`kim_ngoc_khe`, TC s2) | `partial` (5.51, 0%) | **`trap` (6.46, 2%)** | `ky_go` → **`giam_thach`** ✅ | `s2c-d2-brook-clear-abacus` → **same** ✅ | 0 P0 (**+0.95 Craft**, 0 greedy KS), 1 P1 (`B10`: 1 mod); `trap` solely from stale `t1` abacus Elo at NA s0 |

> **Key takeaway on the 4 remaining Heroine `trap` classifications at `+2`:** None of the 4 (`tham_chieu_anh`, `vuong_kim_tri`, `yen_thinh_dang`, `kim_ngoc_khe`) have any P0 build trap — all 4 gained `+0.14` to `+2.89` Craft (now `6.46–7.42`). They only trip `v3.1`'s `severe_elo_collapse` (`eff_elo_pct < 8%`) rule because their Year-0 signature named relics remain frozen at `tier = 0` or `tier = 1` two realms later (the separate Rank 6 Item 4 Relic Tier Ascension design proposal).

---

## 4. Post-Breakthrough Median Combat Elo vs. Native Realm Medians (Before vs. After)

| Target Realm (`s0`) | Native `s0` Med (`Before → After`) | Post-BT Med **Before** (`n`) | Post-BT Med **After** (`n`) | Post-BT Elo Gain | After % of Native `s0` Med |
|---|---:|---:|---:|---:|---:|
| **`truc_co s0`** (`+1` from LK) | `9,538.2 → 9,865.5` | 8,467.1 (88) | **9,591.3** (88) | **+1,124.2** | **97.2%** (was 88.8%) |
| **`ket_dan s0`** (`+1` from TC) | `35,683.2 → 35,487.2` | 32,193.6 (278) | **32,426.3** (278) | **+232.7** | **91.4%** (was 90.2%) |
| **`ket_dan s0`** (`+2` from LK) | `35,683.2 → 35,487.2` | 27,875.2 (88) | **28,624.3** (88) | **+749.1** | **80.7%** (was 78.1%) |
| **`nguyen_anh s0`** (`+2` from TC) | `57,645.1 → 58,237.7` | 51,293.8 (277*) | **52,381.1** (278) | **+1,087.3** | **89.9%** (was 89.0%) |

*\*Before `nguyen_anh s0` had `n = 277` because `ta_thanh_loan` crashed combat compilation; After has all `n = 278` compiled and rated (`ta_thanh_loan = 53,045.0`).*

---

## 5. Remaining Residual Edge Cases & Micro-Fix Assessment

### 5.1 Residual P0 Traps (`4` at Live Y0, `5` at `+1`, `5` at `+2` — down from `53 / 77 / 93`)

1. **Authored `Keen Edge` + Greedy `+block` Notables — `3` chars (`LINT-B02` at Y0 / `+1` / `+2`):**
   - Characters: `doan_hi_hoa` (Tier-A, TC s1, `block=80`), `ky_ngao_mai` (Tier-A, TC s2, `block=30`), `lam_chieu_loan` (Tier-A, TC s2, `block=40`).
   - Root cause: All 3 have `Keen Edge (Lợi Phong)` authored on their Year-0 tree (`closes: block`). The allocator blocks *unauthored* Keystones, and blocks rolling `thuan` shields on breakthrough, but does not yet penalize/skip `+block` notables in `BuildGenerator.allocate()` / `DaoDoAllocator::allocate()` when an already-allocated Keystone closes `block`.
   - Micro-fix option: Set a `forbid_block` bit in the build-profile bitmask when any held effect has `block_shield: true`, down-weighting/skipping `block` notables. (Eliminates **3 of 5** remaining P0s!)
2. **Unscoped Dead Healing Notable — `1` char (`LINT-B19` at `+1` / `+2`):**
   - Character: `cu_van_ly` (Tier-B, TC s1, `gale-courier-scripture`, `+12.0% healing_pct` with 0 healing arts).
   - Root cause: Multi-stat Wind/Wood notable carrying a secondary `healing_pct` mod was allocated when frontier notables exhausted strict matches.
3. **Zero-Damage Primer Dead Scoped Mods — `1` char at Y0 (`gia_chi_lo`) / `1` char at `+1`/`+2` (`dinh_tieu_chu`):**
   - Characters: `gia_chi_lo` (Tier-B, LK s2, Live Y0 only — resolves at `+1`), `dinh_tieu_chu` (Tier-C, LK s0, `+1`/`+2`: 4 dead mods, 0% coherence).
   - Root cause: Both use `straw-sandal-step-primer` (pure evasion/movement starter primer with 0 damaging elemental arts), so Wood-zone offensive notables have 0 matching arts.

### 5.2 Residual P1 Warnings (`51` Y0 / `72` `+1` / `97` `+2` — down from `129 / 206 / 279`)

- **`LINT-B10` (`40 → 56 → 75`):** Minor 1–2 unmatched scoped mods on multi-stat notables when high-realm point budgets (`+1`/`+2`) expand into adjacent elemental clusters.
- **`LINT-B14` (`0 → 12 → 30`):** Completely clean (`0`) at Live Y0; at `+1`/`+2`, late-tree allocation occasionally opens `reserve_eff_pct` notables (`+10%`–`+20%`) on 0-reserve builds (e.g., `yen_thinh_dang`, `bach_loc_linh`, `can_tri_vi`, `doan_to_ba`). Tightening `reserve_eff_pct` skip weight in the allocator would clear most of these `30` P1s.
- **`LINT-B23` (`11 → 5 → 5`):** `attack_pct[el]` matching only zero-damage utility arts on 5 builds (`ha_tinh_can`, `hac_dan_thach`, `han_thuy_mac`, `tham_tinh_sa`, etc.).
- **`LINT-B13` (`0 → 1 → 1`):** Empty notable `tree:2905` in `assets/data/dao_do_map.json` (`chuc_hieu_nghi`).

### 5.3 Natal Attunement (`14` Vanilla-Rolled Despite Named Item)

- All **14** remaining cases (`an_thuy_vu`, `can_tri_vi`, `cat_chau_nuong`, `dau_tien_xuan`, `dinh_hoa_lan`, `dinh_pha_son`, `do_suong_nhi`, `do_thanh_tieu`, `ha_thanh_to`, `hoang_phu_duyen`, `ly_tang_ky`, `sam_man_dang`, `ta_tri_xuan`, `trang_hoi_y`) own **only** a `necklace` (`ngoc_boi`) or `ring` (`nhan`) named accessory, which cannot be attuned as a Natal combat artifact. Zero Natal-eligible signature relics were hijacked (`0 / 108`).
