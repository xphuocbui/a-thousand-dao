# Lower-Realm NPC Breakthrough & Growth Path — Phase 2 Growth Scaling Audit (2026-12-10)

> **Scope:** Full 3-column (`Baseline → Phase 1 → Phase 2`) verification of Phase 2 Growth Scaling Upgrades (#1–#4: Signature Relic Tier Raising / `Thăng Giai`, Controlled Synergistic Keystone Unlock, Smart Aux Synergy Ranking, and Allocator Tightening for `Keen Edge` / `has_reserve` / per-art scope / empty node `tree:2905`) across the exact same **366** lower-realm living cast characters (`11` LK/TC Heroines, all `266` Tier-A/B LK/TC cast, and the deterministic `100`-character stratified Tier-C sample of `50` LK + `50` TC), run with headless Godot 4.7.1 (`tools/qa/audit_npc_breakthrough_growth.gd`, `seed = 0`, zero random cultivators, wall-clock tree budget disabled) and scored with the identical `v3.1` linter & scorer (`lint_compiled_builds.py` + `assign_build_levels.py`, anchored to native realm/stage peer Elo distributions).
> **Preserved Prior Baselines & Phase 1 Artifacts:** `production/qa/npc-breakthrough-growth-audit-2026-12-10.md`, `production/qa/npc_breakthrough_growth_before_snapshots.json`, `production/qa/npc_breakthrough_growth_before_analysis.json`, `production/qa/npc-breakthrough-growth-post-fix-2026-12-10.md`, `production/qa/npc_breakthrough_growth_post_fix_snapshots.json`, `production/qa/npc_breakthrough_growth_post_fix_analysis.json` (plus intact `npc_breakthrough_growth_snapshots.json`).
> **Phase 2 Artifacts:** `production/qa/npc_breakthrough_growth_phase2_snapshots.json`, `production/qa/npc_breakthrough_growth_phase2_analysis.json`.

---

## 1. Executive Summary (`Baseline → Phase 1 → Phase 2`)

Phase 2 upgrades lower-realm NPC progression from **damage-prevention** (Phase 1) to **genuine upward growth**:

- **Signature Relic Tier Raising (`Thăng Giai`):** **155** named signature relics raised across **107** characters (**107** Natal relics raised; **12** relics across **10/10** Natal-eligible Heroines raised `t0 → t1 → t2` or `t1 → t2 → t3`).
- **Controlled Synergistic Keystone Unlocks:** **130** characters (`0` at Live Y0, `71` at `+1`, `130` at `+2`) unlocked **1** synergistic Keystone each (`Ageless Pine` 41, `Rising Tide` 30, `Fire Feeds Fire` 20, `Frost Seal` 17, `Strangling Vines` 13, `Water Begets Wood` 4, `Nirvana` 3, `Metal Begets Water` 2) with **0 Keystone-induced P0 traps** (`LINT-B01 = 0`, `LINT-B02 = 0` from keystones, `LINT-B03 P0 = 0`) and only **1** minor P1 (`ngac_hai_tieu`, `LINT-B03` P1).
- **Heroine Breakthrough Rescue (`10 / 11` `apex` or `high` at `+2`!):** Heroine `+2` `trap` count plunged **`5 → 4 → 1`** (`apex/high`: `5/5`, Mean Craft `6.56 → 7.75 → 8.00`, Mean Elo% `29.7% → 39.8% → 50.3%`, P0 **`0/11`**, P1 `7 → 4 → 1`). Only `Vương Kim Tri` remains at `trap` (`0` P0, `0` P1, `6.76` Craft, `7%` Elo — 1pp below the `8%` `severe_elo_collapse` threshold).
- **Luyện Khí (`Start LK`, `n = 88`) Builds Now Grow Positively Across Two Realms:** Mean Craft climbs **`6.63` (Live Y0) → `7.08` (`+1` TC, `+0.46`) → `6.68` (`+2` KD, `+0.05`)** — **`65.9%` (`58/88`)** improve/maintain Craft at `+1` and **`54.5%` (`48/88`)** still improve/maintain Craft two full realms later at `+2`!
- **Post-Breakthrough Combat Elo Closes the Gap to Native Peers:** `truc_co s0` reaches **`97.7%`** of native median, `ket_dan s0` (from TC) surges **`91.4% → 97.8%`** (`+2,101.3` Elo), `ket_dan s0` (from LK) surges **`80.7% → 87.1%`** (`+2,137.2` Elo), and `nguyen_anh s0` (from TC) rises **`89.9% → 93.4%`** (`+1,725.3` Elo).
- **Allocator Cleanup:** `LINT-B02` Keen Edge P0 at Live Y0 **`3 → 0`**, `LINT-B19` P0 **`1 → 0`**, `LINT-B10` P0 at `+1`/`+2` **`1 → 0`**, `LINT-B13` P1 **`1 → 0`**, `LINT-B14` P1 **`30 → 1`** (`−96.7%`), `LINT-B10` P1 **`75 → 52`** (`−30.7%`), and All-Mod-Nodes (`small` included) mean dead scoped mods at `+2` dropped **`8.64 → 0.66 → 0.39`** (zero drift from Y0's `0.39`).

### 1.1 Headline Invariants (All 366 Audited Cast, `+2` / Final)

| Invariant | Baseline (`+2`) | Phase 1 (`+2`) | Phase 2 (`+2`) | Phase 1 → Phase 2 Delta |
|---|---:|---:|---:|---:|
| **Hard Compile Crashes** | **1** (`ta_thanh_loan`) | **0** | **0** | Preserved (`0`) |
| **`canonical_dao` Preserved (`n = 28`)** | **0 / 28 (0.0%)** | **28 / 28 (100.0%)** | **28 / 28 (100.0%)** | Preserved (`28/28`) |
| **Authored `main_tech` Overwritten** | **277 (75.7%)** | **0 (0.0%)** | **0 (0.0%)** | Preserved (`0`) |
| **Named / Unique / Ward Gear Lost** | `0 / 0 / 0` | `0 / 0 / 0` | **`0 / 0 / 0`** | Preserved (`0`) |
| **Signature Relics Tier-Raised (`Thăng Giai`)** | `0` (`0` chars) | `0` (`0` chars) | **`155` items (`107` chars)** | **+155 relics (+107 chars)** |
| **Natal Relics Tier-Raised / Named Attuned** | `0` / `66` | `0` / `108` | **`107` / `108`** | **+107 Natal raises** |
| **Unauthored Keystones Taken (Clean / Bad P0 / Bad P1)** | `116` greedy (`many` P0) | `0` (all blocked) | **`130` (`129` clean, `0` P0, `1` P1)** | **+130 synergistic KS (`0` P0)** |
| **P0 Chars (`Live Y0 / +1 / +2`)** | `53 / 77 / 93` | `4 / 5 / 5` | **`1 / 4 / 4`** | **−3 Y0 / −1 `+1` / −1 `+2`** |
| **P1 Chars (`Live Y0 / +1 / +2`)** | `129 / 206 / 279` | `51 / 72 / 97` | **`49 / 55 / 56`** | **−2 Y0 / −17 `+1` / −41 `+2`** |
| **All-Mod-Nodes (`small` incl.) P0 Chars (`Y0 / +2`)** | `67 / 102` | `14 / 11` | **`11 / 8`** | **−3 Y0 / −3 `+2`** |
| **All-Mod-Nodes Mean Dead Scoped Mods (`Y0 / +2`)** | `3.45 / 8.64` | `0.43 / 0.66` | **`0.39 / 0.39`** | **−9.3% Y0 / −40.9% `+2`** |

---

## 2. 3-Column Progression Table (`Baseline → Phase 1 → Phase 2`)

> Primary table evaluates allocated `notable + keystone` nodes (100% apples-to-apples with `world_history.json` `tree.targets`, Baseline, and Phase 1).
> `KS` column = greedy unauthored keystones in Baseline (`0` in Phase 1) vs. controlled **synergistic** unauthored keystones unlocked in Phase 2 (`0` Keystone P0 traps; only `1` P1 on `ngac_hai_tieu` in Cohort 2 / Start TC).

| Cohort (`n`) | Snapshot | Phase | P0 Chars (%) | P1 Chars (%) | Mean Craft (Med) | Mean Elo % | `apex / high / solid / partial / trap` | Unauth KS | `main` Over | Relics Raised (`+2`) |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **All Audited (`366`)** | **Live Y0** | Baseline | 53 (14.5%) | 129 (35.2%) | 6.89 (7.03) | 65.3% | `61 / 118 / 76 / 47 / 64` | 7 | 0 | — |
| | | Phase 1 | 4 (1.1%) | 51 (13.9%) | 7.42 (7.57) | 65.2% | `84 / 146 / 71 / 49 / 16` | 0 | 0 | — |
| | | **Phase 2** | **1 (0.3%)** | **49 (13.4%)** | **7.46 (7.62)** | **65.1%** | **`89 / 146 / 70 / 48 / 13`** | **0** | **0** | — |
| | **`+1` Realm** | Baseline | 77 (21.0%) | 206 (56.3%) | 6.10 (5.83) | 37.6% | `35 / 61 / 58 / 77 / 135` | 105 | 27 | 0 |
| | | Phase 1 | 5 (1.4%) | 72 (19.7%) | 6.97 (7.00) | 39.4% | `54 / 108 / 60 / 94 / 50` | 0 | 0 | 0 |
| | | **Phase 2** | **4 (1.1%)** | **55 (15.0%)** | **7.10 (7.12)** | **46.8%** | **`70 / 118 / 69 / 74 / 35`** | **71** | **0** | **155 (`107` ch)** |
| | **`+2` Realms** | Baseline | 93 (25.4%) | 279 (76.2%) | 5.21 (4.80) | 17.1% | `11 / 32 / 57 / 84 / 182` | 116 | 277 | 0 |
| | | Phase 1 | 5 (1.4%) | 97 (26.5%) | 6.39 (6.29) | 19.5% | `30 / 74 / 76 / 93 / 93` | 0 | 0 | 0 |
| | | **Phase 2** | **4 (1.1%)** | **56 (15.3%)** | **6.74 (6.64)** | **27.5%** | **`40 / 88 / 109 / 64 / 65`** | **130** | **0** | **155 (`107` ch)** |
| **Cohort 1: Heroines (`11`)** | **Live Y0** | Baseline | 2 (18.2%) | 1 (9.1%) | 8.23 (8.99) | 91.0% | `6 / 3 / 0 / 0 / 2` | 2 | 0 | — |
| | | Phase 1 | 0 (0.0%) | 1 (9.1%) | 9.09 (9.00) | 91.2% | `9 / 2 / 0 / 0 / 0` | 0 | 0 | — |
| | | **Phase 2** | **0 (0.0%)** | **1 (9.1%)** | **9.09 (9.00)** | **91.2%** | **`9 / 2 / 0 / 0 / 0`** | **0** | **0** | — |
| | **`+1` Realm** | Baseline | 2 (18.2%) | 4 (36.4%) | 7.39 (8.01) | 59.8% | `4 / 3 / 1 / 0 / 3` | 5 | 0 | 0 |
| | | Phase 1 | 0 (0.0%) | 3 (27.3%) | 8.48 (8.52) | 64.3% | `8 / 1 / 0 / 1 / 1` | 0 | 0 | 0 |
| | | **Phase 2** | **0 (0.0%)** | **1 (9.1%)** | **8.49 (8.49)** | **72.6%** | **`9 / 1 / 0 / 0 / 1`** | **1** | **0** | **12 (`10` ch)** |
| | **`+2` Realms** | Baseline | 1 (9.1%) | 7 (63.6%) | 6.56 (6.63) | 29.7% | `3 / 2 / 0 / 1 / 5` | 6 | 3 | 0 |
| | | Phase 1 | 0 (0.0%) | 4 (36.4%) | 7.75 (7.42) | 39.8% | `5 / 0 / 1 / 1 / 4` | 0 | 0 | 0 |
| | | **Phase 2** | **0 (0.0%)** | **1 (9.1%)** | **8.00 (7.79)** | **50.3%** | **`5 / 5 / 0 / 0 / 1`** | **3** | **0** | **12 (`10` ch)** |
| **Cohort 2: Tier-A/B (`266`)** | **Live Y0** | Baseline | 42 (15.8%) | 99 (37.2%) | 7.15 (7.36) | 70.5% | `59 / 90 / 49 / 24 / 44` | 5 | 0 | — |
| | | Phase 1 | 4 (1.5%) | 42 (15.8%) | 7.75 (7.86) | 70.5% | `81 / 111 / 42 / 25 / 7` | 0 | 0 | — |
| | | **Phase 2** | **1 (0.4%)** | **40 (15.0%)** | **7.81 (7.88)** | **70.5%** | **`86 / 111 / 41 / 24 / 4`** | **0** | **0** | — |
| | **`+1` Realm** | Baseline | 57 (21.4%) | 152 (57.1%) | 6.23 (6.10) | 39.7% | `30 / 48 / 43 / 47 / 98` | 74 | 25 | 0 |
| | | Phase 1 | 4 (1.5%) | 58 (21.8%) | 7.15 (7.20) | 40.8% | `45 / 87 / 38 / 63 / 33` | 0 | 0 | 0 |
| | | **Phase 2** | **2 (0.8%)** | **45 (16.9%)** | **7.25 (7.25)** | **49.7%** | **`60 / 87 / 51 / 48 / 20`** | **58** | **0** | **153 (`105` ch)** |
| | **`+2` Realms** | Baseline | 75 (28.2%) | 201 (75.6%) | 5.42 (4.80) | 19.5% | `8 / 31 / 43 / 54 / 130` | 81 | 197 | 0 |
| | | Phase 1 | 4 (1.5%) | 75 (28.2%) | 6.57 (6.44) | 21.5% | `25 / 61 / 60 / 62 / 58` | 0 | 0 | 0 |
| | | **Phase 2** | **2 (0.8%)** | **46 (17.3%)** | **6.87 (6.75)** | **30.7%** | **`36 / 64 / 91 / 38 / 37`** | **93** | **0** | **153 (`105` ch)** |
| **Cohort 3: Tier-C (`100`)** | **Live Y0** | Baseline | 11 (11.0%) | 30 (30.0%) | 6.19 (6.17) | 51.5% | `2 / 28 / 27 / 23 / 20` | 2 | 0 | — |
| | | Phase 1 | 0 (0.0%) | 9 (9.0%) | 6.54 (6.58) | 51.1% | `3 / 35 / 29 / 24 / 9` | 0 | 0 | — |
| | | **Phase 2** | **0 (0.0%)** | **9 (9.0%)** | **6.53 (6.58)** | **50.9%** | **`3 / 35 / 29 / 24 / 9`** | **0** | **0** | — |
| | **`+1` Realm** | Baseline | 20 (20.0%) | 54 (54.0%) | 5.75 (5.46) | 32.1% | `5 / 13 / 15 / 30 / 37` | 31 | 2 | 0 |
| | | Phase 1 | 1 (1.0%) | 14 (14.0%) | 6.50 (6.36) | 35.5% | `9 / 21 / 22 / 31 / 17` | 0 | 0 | 0 |
| | | **Phase 2** | **2 (2.0%)** | **10 (10.0%)** | **6.71 (6.77)** | **39.2%** | **`10 / 31 / 18 / 26 / 15`** | **13** | **0** | **2 (`2` ch)** |
| | **`+2` Realms** | Baseline | 18 (18.0%) | 78 (78.0%) | 4.66 (4.39) | 10.7% | `3 / 1 / 14 / 30 / 52` | 35 | 80 | 0 |
| | | Phase 1 | 1 (1.0%) | 22 (22.0%) | 5.92 (5.79) | 14.1% | `5 / 13 / 16 / 31 / 35` | 0 | 0 | 0 |
| | | **Phase 2** | **2 (2.0%)** | **10 (10.0%)** | **6.39 (6.29)** | **18.9%** | **`4 / 24 / 18 / 26 / 28`** | **37** | **0** | **2 (`2` ch)** |
| **Start LK → TC → KD (`88`)** | **Live Y0** | Baseline | 5 (5.7%) | 13 (14.8%) | 6.48 (6.33) | 61.2% | `5 / 26 / 30 / 15 / 12` | 1 | 0 | — |
| | | Phase 1 | 1 (1.1%) | 6 (6.8%) | 6.63 (6.60) | 61.1% | `6 / 28 / 31 / 15 / 8` | 0 | 0 | — |
| | | **Phase 2** | **1 (1.1%)** | **6 (6.8%)** | **6.63 (6.60)** | **61.1%** | **`6 / 28 / 31 / 15 / 8`** | **0** | **0** | — |
| | **`+1` Realm** | Baseline | 13 (14.8%) | 35 (39.8%) | 6.33 (6.24) | 47.9% | `12 / 16 / 15 / 25 / 20` | 30 | 0 | 0 |
| | | Phase 1 | 1 (1.1%) | 12 (13.6%) | 6.87 (7.02) | 51.3% | `14 / 31 / 17 / 17 / 9` | 0 | 0 | 0 |
| | | **Phase 2** | **3 (3.4%)** | **9 (10.2%)** | **7.08 (7.22)** | **52.7%** | **`19 / 29 / 13 / 17 / 10`** | **0** | **0** | **9 (`9` ch)** |
| | **`+2` Realms** | Baseline | 18 (20.5%) | 55 (62.5%) | 4.91 (4.49) | 17.0% | `6 / 3 / 5 / 23 / 51` | 36 | 51 | 0 |
| | | Phase 1 | 1 (1.1%) | 19 (21.6%) | 6.07 (5.92) | 23.5% | `9 / 13 / 9 / 24 / 33` | 0 | 0 | 0 |
| | | **Phase 2** | **3 (3.4%)** | **9 (10.2%)** | **6.68 (6.62)** | **28.2%** | **`9 / 22 / 5 / 23 / 29`** | **25** | **0** | **9 (`9` ch)** |
| **Start TC → KD → NA (`278`)** | **Live Y0** | Baseline | 48 (17.3%) | 116 (41.7%) | 7.01 (7.29) | 66.6% | `56 / 92 / 46 / 32 / 52` | 6 | 0 | — |
| | | Phase 1 | 3 (1.1%) | 45 (16.2%) | 7.67 (7.83) | 66.4% | `78 / 118 / 40 / 34 / 8` | 0 | 0 | — |
| | | **Phase 2** | **0 (0.0%)** | **43 (15.5%)** | **7.72 (7.84)** | **66.4%** | **`83 / 118 / 39 / 33 / 5`** | **0** | **0** | — |
| | **`+1` Realm** | Baseline | 64 (23.0%) | 171 (61.5%) | 6.02 (5.79) | 34.4% | `23 / 45 / 43 / 52 / 115` | 75 | 27 | 0 |
| | | Phase 1 | 4 (1.4%) | 60 (21.6%) | 7.01 (6.99) | 35.6% | `40 / 77 / 43 / 77 / 41` | 0 | 0 | 0 |
| | | **Phase 2** | **1 (0.4%)** | **46 (16.5%)** | **7.11 (7.12)** | **45.0%** | **`51 / 89 / 56 / 57 / 25`** | **71** | **0** | **146 (`98` ch)** |
| | **`+2` Realms** | Baseline | 75 (27.0%) | 224 (80.6%) | 5.31 (4.80) | 17.1% | `5 / 29 / 52 / 61 / 131` | 80 | 226 | 0 |
| | | Phase 1 | 4 (1.4%) | 78 (28.1%) | 6.49 (6.36) | 18.2% | `21 / 61 / 67 / 69 / 60` | 0 | 0 | 0 |
| | | **Phase 2** | **1 (0.4%)** | **47 (16.9%)** | **6.76 (6.65)** | **27.3%** | **`31 / 66 / 104 / 41 / 36`** | **105** | **0** | **146 (`98` ch)** |

*(Phase 2 Authored Y0 reference on refreshed `cast_ratings.json`: All 366 = `0` P0, `0` P1, Mean Craft `7.49` (med `7.62`), Mean Elo `65.1%`, `86/151/66/50/13`; Heroines = `0` P0, `0` P1, Mean Craft `9.30` (med `9.44`), Mean Elo `91.2%`, `11/11` `apex`.)*

> **Highlight — Do very low-realm Luyện Khí (`88`) builds grow better in Phase 2?**
> **Yes — decisively.** In Baseline, `Start LK` collapsed from `6.48` at Live Y0 to `4.91` at `+2` (`51/88` `trap`). In Phase 1, it still dipped from `6.63` to `6.07`. In **Phase 2**, `Start LK` rises from **`6.63` (med `6.60`) → `7.08` (med `7.22`) at `+1` TC → `6.68` (med `6.62`) at `+2` KD** — finishing **above** its Live Y0 Mean and Median Craft even two realms later, with `25` clean Synergistic Keystones unlocked at KD (`0` Keystone errors) and `9/9` LK named relics tier-raised `t0 → t1 → t2`.

---

## 3. All 11 LK/TC Heroines (`Baseline +2 → Phase 1 +2 → Phase 2 +2`)

**11 / 11 Heroines** preserve **`0` P0 traps**, **`11 / 11` exact `canonical_dao`**, **`0` `main_tech` overwrites**, **`10 / 10` Natal-eligible signature relics attuned AND tier-raised by +2 tiers**, and **10 / 11** now finish at **`apex` (`5`) or `high` (`5`)** two full realms after Year 0!

| Heroine (`key`, Start) | Baseline `+2` | Phase 1 `+2` | **Phase 2 `+2`** (Elo) | Dao Way | Natal Relic & Tier (`Y0 → +2`) | Synergistic Keystone (`+2`) | Remaining Issues (`+2`) |
|---|---|---|---|---|---|---|---|
| **Hứa Thải Điệp** (`hua_thai_diep`, TC s2) | `apex` (9.30, 69%) | `apex` (9.54, 85%) | **`apex` (9.62, 85%)** (`63,224.8`) | `y_med` ✅ | `s2c-d2-lingzhi-butterfly-gourd` (`t1→t3`) ✅ | **`Ageless Pine`** ✅ | Clean (`0` P0, `0` P1) |
| **Liễu Bình Lan** (`lieu_binh_lan`, TC s2) | `trap` (3.98, 2%) | `apex` (8.84, 54%) | **`apex` (8.83, 62%)** (`59,149.3`) | `bich_thuy` ✅ | `s2c-d2-duckweed-lotus-blade` (`t1→t3`) ✅ | **`Rising Tide`** ✅ | Clean (`0` P0, `0` P1) |
| **Đỗ Thanh Tiêu** (`do_thanh_tieu`, LK s1) | `apex` (8.98, 79%) | `apex` (8.65, 87%) | **`apex` (8.57, 92%)** (`43,785.5`) | `dan` ✅ | `vanilla:ho_lo` *(pendant is `necklace`)* | — | Clean (`0` P0, `0` P1) |
| **Lý Hồng Sa** (`ly_hong_sa`, TC s2) | `high` (7.04, 31%) | `apex` (8.52, 85%) | **`apex` (8.52, 92%)** (`66,991.2`) | `thu` ✅ | `s2c-d2-crimson-oasis-bell` (`t1→t3`) ✅ *(+veil `t1→t3`)* | — | 1 minor P1 (`B10`: 2 dead mods) |
| **Bạch Ngưng Lộ** (`bach_ngung_lo`, LK s2) | `apex` (8.85, 91%) | `apex` (8.71, 60%) | **`apex` (8.22, 84%)** (`41,454.8`) | `suong` ✅ | `s2c-d2-celadon-steam-bowl` (`t0→t2`) ✅ | **`Frost Seal`** ✅ | Clean (`0` P0, `0` P1; **+24pp Elo%!**) |
| **Thẩm Chiếu Ảnh** (`tham_chieu_anh`, TC s0) | `trap` (4.53, 2%) | `trap` (7.42, 0%) | **`high` (7.79, 23%)** (`55,290.8`) 🚀 | `nhat_thuc` ✅ | `s2a-a12-sun-stele-sanctuary-shield` (`t1→t3`) ✅ | — | Clean (`0` P0, `0` P1; **escaped `trap`, +23pp Elo%!**) |
| **Ninh Dạ Đăng** (`ninh_da_dang`, LK s2) | `trap` (5.59, 6%) | `partial` (7.28, 16%) | **`high` (7.74, 32%)** (`32,351.4`) 🚀 | `tam_dang` ✅ | `s2c-d2-wreck-oil-ferry-lantern` (`t0→t2`) ✅ | — | Clean (`0` P0, `0` P1; **+16pp Elo%!**) |
| **Kim Ngọc Khê** (`kim_ngoc_khe`, TC s2) | `partial` (5.51, 0%) | `trap` (6.46, 2%) | **`high` (7.36, 8%)** (`52,860.6`) 🚀 | `giam_thach` ✅ | `s2c-d2-brook-clear-abacus` (`t1→t3`) ✅ | — | Clean (`0` P0, `0` P1; **escaped `trap`, +0.90 Craft!**) |
| **Triệu Xích Hà** (`trieu_xich_ha`, LK s2) | `high` (7.00, 41%) | `solid` (6.43, 41%) | **`high` (7.33, 53%)** (`36,232.0`) 🚀 | `kiem` ✅ | `s2c-d2-dusk-marker-blade` (`t0→t2`) ✅ | — | Clean (`0` P0, `0` P1; **+0.90 Craft, +12pp Elo%!**) |
| **Yến Thính Đăng** (`yen_thinh_dang`, TC s2) | `trap` (4.73, 2%, P0=1) | `trap` (6.58, 2%) | **`high` (7.26, 15%)** (`53,249.8`) 🚀 | `chiem_omen` ✅ | `s2c-d1-black-lacquer-skiff-lantern` (`t1→t3`) ✅ *(+robe `t1→t3`)* | — | Clean (`0` P0, `0` P1; **`B14` cleared, escaped `trap`!**) |
| **Vương Kim Tri** (`vuong_kim_tri`, LK s2) | `trap` (6.63, 2%) | `trap` (6.77, 7%) | **`trap` (6.76, 7%)** (`27,717.1`) | `tu_bao` ✅ | `s2c-d2-shadow-ledger-brush` (`t0→t2`) ✅ | — | `0` P0, `0` P1 (`B10` cleared!); `7%` Elo is 1pp below `8%` `severe_elo_collapse` |

---

## 4. Post-Breakthrough Median Combat Elo vs. Native Realm Medians (`Baseline → Phase 1 → Phase 2`)

| Target Realm (`s0`) | Native `s0` Med (`Base → P1 → P2`) | Baseline Post-BT (`% Nat`) | Phase 1 Post-BT (`% Nat`) | **Phase 2 Post-BT (`% Nat`)** | P1 → P2 Gain |
|---|---:|---:|---:|---:|---:|
| **`truc_co s0`** (`+1` from LK, `n = 88`) | `9,538.2 → 9,865.5 → 9,749.4` | 8,467.1 (`88.8%`) | 9,591.3 (`97.2%`) | **9,520.4 (`97.7%`)** | **+0.5pp vs Native** |
| **`ket_dan s0`** (`+1` from TC, `n = 278`) | `35,683.2 → 35,487.2 → 35,313.8` | 32,193.6 (`90.2%`) | 32,426.3 (`91.4%`) | **34,527.6 (`97.8%`)** | **+2,101.3 (+6.4pp!)** |
| **`ket_dan s0`** (`+2` from LK, `n = 88`) | `35,683.2 → 35,487.2 → 35,313.8` | 27,875.2 (`78.1%`) | 28,624.3 (`80.7%`) | **30,761.5 (`87.1%`)** | **+2,137.2 (+6.4pp!)** |
| **`nguyen_anh s0`** (`+2` from TC, `n = 278`) | `57,645.1 → 58,237.7 → 57,913.3` | 51,293.8 (`89.0%`)* | 52,381.1 (`89.9%`) | **54,106.4 (`93.4%`)** | **+1,725.3 (+3.5pp!)** |

*\*Baseline `nguyen_anh s0` had `n = 277` due to `ta_thanh_loan` compile crash; Phase 1 & Phase 2 have all `n = 278` compiled and rated.*

---

## 5. Per-Rule `LINT-B*` Residual Counts (`Baseline → Phase 1 → Phase 2`, All 366)

| Rule ID | Severity | Baseline (`Y0 → +1 → +2`) | Phase 1 (`Y0 → +1 → +2`) | **Phase 2 (`Y0 → +1 → +2`)** | P1 → P2 (`+2`) | Diagnostic Notes |
|---|---|---:|---:|---:|---:|---|
| **`LINT-B01`** | P0 | `0 → 0 → 0` | `0 → 0 → 0` | **`0 → 0 → 0`** | `0` | **0** Keystone `only_tag` strips |
| **`LINT-B02`** | P0 | `3 → 16 → 17` | `3 → 3 → 3` | **`0 → 1 → 1`** | **−2 (−66.7%)** | **Y0 `3 → 0`!** All 3 Keen Edge chars have `0` `+block` notables; 1 residual at `+1/+2` (`lam_chieu_loan`, `block=10` from unlocked aux `army-breaker-spear`) |
| **`LINT-B03`** | P0 | `1 → 12 → 10` | `0 → 0 → 0` | **`0 → 0 → 0`** | `0` | **0** Keystone-induced P0s across all `130` unlocked Keystones! |
| **`LINT-B04`** | P0 | `0 → 0 → 4` | `0 → 0 → 0` | **`0 → 0 → 0`** | `0` | Clean |
| **`LINT-B06`** | P0 | `0 → 0 → 1` | `0 → 0 → 0` | **`0 → 0 → 0`** | `0` | Clean |
| **`LINT-B07`** | P0 | `0 → 0 → 0` | `0 → 0 → 0` | **`0 → 0 → 0`** | `0` | Clean |
| **`LINT-B08`** | P0 | `9 → 14 → 31` | `0 → 0 → 0` | **`0 → 0 → 0`** | `0` | Clean |
| **`LINT-B10`** | P0 | `31 → 16 → 16` | `1 → 1 → 1` | **`1 → 0 → 0`** | **−1 (−100%)** | **`+1`/`+2` cleared to `0`!** Only Y0 `gia_chi_lo` (`straw-sandal-step-primer` 0-dmg primer, resolves at `+1`) |
| **`LINT-B17`** | P0 | `0 → 13 → 4` | `0 → 0 → 0` | **`0 → 3 → 3`** | `+3` | 3 LK `wutong-dawn-breath` chars (`kha_thanh_mieu`, `khuc_que_diep`, `quach_tieu_dao`) unlock `shao-remnant-score` (`remnant-next-movement`) alongside a second `[song]` aux on TC breakthrough |
| **`LINT-B19`** | P0 | `13 → 18 → 27` | `0 → 1 → 1` | **`0 → 0 → 0`** | **−1 (−100%)** | Eliminated (`cu_van_ly` cleared!) |
| **`LINT-B03`** | P1 | `0 → 16 → 21` | `0 → 0 → 0` | **`0 → 1 → 1`** | `+1` | 1 minor P1: `ngac_hai_tieu` unlocked `Metal Begets Water` with 0 compiled Metal producers (`whale-line-harpoon` aux metal art uncompiled in active slots) |
| **`LINT-B10`** | P1 | `114 → 185 → 263` | `40 → 56 → 75` | **`38 → 50 → 52`** | **−23 (−30.7%)** | Per-art scope tightening cut `+2` P1s by 30.7% |
| **`LINT-B12`** | P1 | `0 → 1 → 1` | `0 → 0 → 0` | **`0 → 0 → 0`** | `0` | Clean |
| **`LINT-B13`** | P1 | `0 → 1 → 2` | `0 → 1 → 1` | **`0 → 0 → 0`** | **−1 (−100%)** | Eliminated (`tree:2905` skipped!) |
| **`LINT-B14`** | P1 | `16 → 25 → 42` | `0 → 12 → 30` | **`0 → 1 → 1`** | **−29 (−96.7%)** | `reserve_eff_pct` leaks eliminated (`30 → 0`); 1 residual is `dinh_pha_son` ward stat with 0 ward arts |
| **`LINT-B20`** | P1 | `0 → 0 → 0` | `0 → 0 → 0` | **`0 → 2 → 2`** | `+2` | 2 homograph weapon base rolls (`bien_am_pham` `cham` on bow kit; `ho_tam_ky` `mao` on spear kit) |
| **`LINT-B23`** | P1 | `19 → 28 → 29` | `11 → 5 → 5` | **`11 → 3 → 3`** | **−2 (−40.0%)** | 3 zero-damage elemental art builds (`han_thuy_mac`, `khong_da_hanh`, `yen_hoi_do`) |

### 5.1 Synergistic Keystones Unlocked (Phase 2 Breakdown)

- **Live Y0:** `0` unauthored Keystones (`0` bad).
- **`+1` Realm (`71` chars, `71` keystones):** `Ageless Pine` (25), `Rising Tide` (13), `Fire Feeds Fire` (13), `Frost Seal` (8), `Strangling Vines` (7), `Nirvana` (3), `Water Begets Wood` (1), `Metal Begets Water` (1).
- **`+2` Realms (`130` chars, `130` keystones):** `Ageless Pine` (41), `Rising Tide` (30), `Fire Feeds Fire` (20), `Frost Seal` (17), `Strangling Vines` (13), `Water Begets Wood` (4), `Nirvana` (3), `Metal Begets Water` (2).
- **Safety Gate:** **0 / 130** triggered `LINT-B01`, `LINT-B02`, or `LINT-B03` **P0**; **1 / 130** (`ngac_hai_tieu`) triggered a minor `LINT-B03` **P1** (`Metal Begets Water` with 0 compiled Metal producers).

---

## 6. Growth Verdict (`Live Y0 → +1` and `Live Y0 → +2`, Phase 1 vs. Phase 2)

Explicit count of characters who **improved or maintained** (`>= Live Y0`) their `v3_craft_score`, `v3_mimic_tier`, and `eff_elo_pct`:

| Cohort (`n`) | Horizon | Phase | Craft Improved / Maint (`>= Y0`) | Craft `>= −0.25` | Mean ΔCraft (Med) | Mimic Tier Improved / Maint (`>= Y0`) | Elo % Improved / Maint (`>= Y0`) |
|---|---|---|---:|---:|---:|---:|---:|
| **Start LK (`88`)** | **`Y0 → +1`** | Phase 1 | `50 / 88 (56.8%)` | — | `+0.25` | `73 / 88 (83.0%)` | `27 / 88 (30.7%)` |
| | | **Phase 2** | **`58 / 88 (65.9%)`** *(58 imp, 0 same)* | **`64 / 88 (72.7%)`** | **`+0.46 (+0.36)`** | **`70 / 88 (79.5%)`** *(32 imp, 38 same)* | **`28 / 88 (31.8%)`** |
| | **`Y0 → +2`** | Phase 1 | `32 / 88 (36.4%)` | — | `−0.55` | `39 / 88 (44.3%)` | `7 / 88 (8.0%)` |
| | | **Phase 2** | **`48 / 88 (54.5%)`** *(48 imp, 0 same)* | **`53 / 88 (60.2%)`** | **`+0.05 (+0.12)`** | **`44 / 88 (50.0%)`** *(22 imp, 22 same)* | **`12 / 88 (13.6%)`** |
| **All Audited (`366`)** | **`Y0 → +1`** | Phase 1 | `112 / 366 (30.6%)` | — | `−0.45` | `202 / 366 (55.2%)` | `33 / 366 (9.0%)` |
| | | **Phase 2** | **`133 / 366 (36.3%)`** *(132 imp, 1 same)* | **`163 / 366 (44.5%)`** | **`−0.36 (−0.40)`** | **`211 / 366 (57.7%)`** *(77 imp, 134 same)* | **`52 / 366 (14.2%)`** |
| | **`Y0 → +2`** | Phase 1 | `74 / 366 (20.2%)` | — | `−1.02` | `128 / 366 (35.0%)` | `13 / 366 (3.6%)` |
| | | **Phase 2** | **`105 / 366 (28.7%)`** *(104 imp, 1 same)* | **`126 / 366 (34.4%)`** | **`−0.72 (−0.80)`** | **`147 / 366 (40.2%)`** *(62 imp, 85 same)* | **`27 / 366 (7.4%)`** |
| **Heroines (`11`)** | **`Y0 → +1`** | Phase 1 | `2 / 11 (18.2%)` | — | `−0.60` | `8 / 11 (72.7%)` | `1 / 11 (9.1%)` |
| | | **Phase 2** | **`3 / 11 (27.3%)`** *(3 imp, 0 same)* | **`4 / 11 (36.4%)`** | **`−0.59 (−0.82)`** | **`9 / 11 (81.8%)`** *(2 imp, 7 same)* | **`1 / 11 (9.1%)`** |
| | **`Y0 → +2`** | Phase 1 | `3 / 11 (27.3%)` | — | `−1.32` | `5 / 11 (45.5%)` | `0 / 11 (0.0%)` |
| | | **Phase 2** | **`3 / 11 (27.3%)`** *(3 imp, 0 same)* | **`3 / 11 (27.3%)`** | **`−1.09 (−1.25)`** | **`5 / 11 (45.5%)`** *(2 imp, 3 same)* | **`0 / 11 (0.0%)`** |
| **Start TC (`278`)** | **`Y0 → +1`** | Phase 1 | `62 / 278 (22.3%)` | — | `−0.67` | `129 / 278 (46.4%)` | `6 / 278 (2.2%)` |
| | | **Phase 2** | **`75 / 278 (27.0%)`** *(74 imp, 1 same)* | **`99 / 278 (35.6%)`** | **`−0.62 (−0.64)`** | **`141 / 278 (50.7%)`** *(45 imp, 96 same)* | **`24 / 278 (8.6%)`** |
| | **`Y0 → +2`** | Phase 1 | `42 / 278 (15.1%)` | — | `−1.16` | `89 / 278 (32.0%)` | `6 / 278 (2.2%)` |
| | | **Phase 2** | **`57 / 278 (20.5%)`** *(56 imp, 1 same)* | **`73 / 278 (26.3%)`** | **`−0.97 (−0.99)`** | **`103 / 278 (37.1%)`** *(40 imp, 63 same)* | **`15 / 278 (5.4%)`** |

### Growth Interpretation
1. **Start LK (`88`) achieves true net-positive growth:** Both Mean (`+0.46` at `+1`, `+0.05` at `+2`) and Median (`+0.36` at `+1`, `+0.12` at `+2`) Craft deltas are **positive** across both breakthroughs, with **65.9%** improving/maintaining at `+1` and **54.5%** at `+2` (up from `36.4%` in Phase 1).
2. **All 366 (`+2`) sees a major lift across every growth axis:** Craft improved/maintained jumps **`20.2% → 28.7%`** (`+31` characters), Mimic Tier improved/maintained jumps **`35.0% → 40.2%`** (`+19` characters), and Elo% improved/maintained **more than doubles** (`3.6% → 7.4%`), despite newly broken-through `s0` characters being benchmarked against native full-realm KD/NA peers (including `s2`/`s3` elders with higher realm-native manuals).
3. **Tiny follow-up micro-polish candidates (non-blocking):**
   - Check `remnant-next-movement` vs `[song]` arts across **all unlocked layers** of `c.main_tech` + same-breakthrough aux slots in `_unlock_aux_on_breakthrough()` (`3` `LINT-B17` P0s on `wutong-dawn-breath` LK builds).
   - Check passive `block` mods on candidate aux manuals when `forbid_block` (`Keen Edge`) is active (`1` `LINT-B02` P0 on `lam_chieu_loan` at `+1`/`+2`).
   - Require `Metal Begets Water` unlock check to verify a **compiled** Metal producer (not an unslotted aux art) (`1` `LINT-B03` P1 on `ngac_hai_tieu`).
   - Add `mao`/`cham` homograph guard to breakthrough fallback weapon base selection (`2` `LINT-B20` P1s on `bien_am_pham` and `ho_tam_ky`).
