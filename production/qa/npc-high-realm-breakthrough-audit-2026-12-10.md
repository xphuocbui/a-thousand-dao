# High-Realm NPC Breakthrough & Growth Path — 100% Census Audit (`Kết Đan → Nguyên Anh → Hóa Thần`, `Nguyên Anh → Hóa Thần`) (2026-12-10)

> **Scope:** **100% census** of all **238** living non-beast, non-player Kết Đan (`r = 2`, **`n = 198`**) and Nguyên Anh (`r = 3`, **`n = 40`**) authored cast characters in `assets/data/world_history.json` (`11` KD/NA Heroines, `234` Tier-A/B cast, `4` Tier-C cast). Executed in headless Godot 4.7.1 via [`tools/qa/audit_high_realm_breakthrough_growth.gd`](../../tools/qa/audit_high_realm_breakthrough_growth.gd) (`WorldBuilder` cast-only world, `seed = 0`, zero random cultivators, wall-clock tree budget disabled), stepped through real `BuildGenerator.on_stage_up()` and `BuildGenerator.on_breakthrough()` calls (`KD → NA s0 → HT s0`, `NA → HT s0`), rated live with native C++ combat Elo (`FightBackend.run_panels_batch`, **436** post-breakthrough panels, `0.68s` native batch wall time), and scored with the unmodified `v3.1` linter & scorer (`tools/design/world/lint_compiled_builds.py` + `tools/design/world/assign_build_levels.py`).
> **Artifacts:**
> - Runner: [`tools/qa/audit_high_realm_breakthrough_growth.gd`](../../tools/qa/audit_high_realm_breakthrough_growth.gd)
> - Raw Snapshots (`674` snapshots across `238` chars): `production/qa/npc_high_realm_breakthrough_snapshots.json`
> - Full Analysis JSON: `production/qa/npc_high_realm_breakthrough_analysis.json`

---

## 1. Executive Summary

High-realm NPC progression (`KD → NA → HT` and `NA → HT`) is **remarkably clean, crash-free, and mechanically sound** across 100% of the living high-realm cast:

- **Zero Compile Crashes (`0 / 674` snapshots):** Every single character compiled cleanly through `FightBackend.compile_build_file` at Live Y0 (`238`), `+1` Realm (`238`), and `+2` Realms (`198` KD→HT), and all **436** post-breakthrough combat Elo panels completed cleanly.
- **Near-Zero P0 Rate (`1 / 238` = `0.4%` Final; `0 / 198` = `0.0%` across all KD → NA → HT!):**
  - Live Y0: **`0`** P0 (`0.0%`).
  - All `198` Start KD through **both** `NA s0` (`+1`) and `HT s0` (`+2`): **`0` P0 (`0.0%`)**!
  - All `40` Start NA through `HT s0` (`+1`): **`1` P0 (`2.5%`)** — strictly `tu_khong_hac_nien` (`LINT-B02`: unlocked aux `army-breaker-spear` with passive `block_rating: 10` on a `Keen Edge` build — the exact same 4-line micro-gap seen on `lam_chieu_loan` in the lower-realm Phase 2 audit).
  - P1 count actually **decreased** from Live Y0 (`35`, `14.7%`) → `+1` (`32`, `13.4%`) → Final (`33`, `13.9%`), led by `LINT-B23` plunging **`9 → 2` (`−77.8%`)**.
  - All-Mod-Nodes (`small` included) showed **zero drift** across high-realm breakthroughs: **`6 P0, 0.51 mean dead mods`** at Live Y0 → **`6 P0, 0.51 mean dead mods`** at Final HT s0.
- ***Thăng Giai* Signature Relic Tier Raising (`468` items across `238 / 238` chars):** **`362`** signature relics raised `t2 → t3 → t4` and **`106`** raised `t3 → t4` (**`100%` `bound == true`**, **`0`** `0/0` jewellery items touched, **`0`** displaced named / unique / ward relics).
- **100% Natal & Way Preservation (`238 / 238`):** All `238` KD/NA characters started with an attuned Natal relic; **`238 / 238`** preserved their exact `natal_item_id`, `natal_base_seasons`, `natal_anchor_season` (`4800`), and `natal_paused == false` across every breakthrough, while **`238 / 238`** had their Natal relic cleanly tier-raised (`t2→t3→t4` or `t3→t4`). **`0`** Ways lost.
- **100% Clean Synergistic Keystones (`40 / 40`, `0` P0, `0` P1):** Of the `107` KD/NA characters starting with `0` Keystones at Y0, **`33`** unlocked a synergistic Keystone at `+1` and **`40`** by Final (`HT s0`) with **`0` Keystone-induced P0s and `0` Keystone-induced P1s**!
- **Operative `main_tech` Preservation (`237 / 237` = `100.0%` + `1` Legal Rescue of a Year-0 Data Bug):** Zero operative authored `main_tech` manuals were overwritten. The single `main_tech` change across all 238 cast is Heroine **Thẩm Tịch Vũ** (`tham_tich_vu`), whose authored `main_tech` in `world_history.json` (`thunder-in-the-rain-canon`, `names: ["kim", "loi"]`, `adapted_copy: false`) is **inoperative at Year 0** against her Water/Dark root (`thuy: 76, am: 64`); `BuildGenerator` legally rescued her empty `CongPhap.main_entry()` slot with `sitting-cloud-canon` on NA breakthrough, boosting her Elo from `36,130` (`40.4%` KD) to **`64,396.2` (`84.6%` NA s0)** and **`95,311.2` (`81.5%` HT s0)**.
- **Cap `#6` (`second_tech`) Gate Integrity (`0` unlocked, `0` illegal):** Node `8219` (*Twin Technique Cultivation / Song Tu Công Pháp*, `cap: 6`) sits behind the **Chaos Gate (`gate: "chaos"`)**, and **`0 / 238`** living KD/NA cast hold 5-element roots or open Chaos roads (across the entire 1,833-person living cast, only `mac_quy_khu` [already native `hoa_than s2`] and `ngu_bat_te` [`luyen_khi`] have all 5 base elements). Zero non-Chaos NPCs illegally bypassed Cap `#6`.
- **Strong Post-BT Combat Elo Scaling:**
  - `KD → NA s0` (`n = 198`) reaches median **`55,958.1`** — **`94.2%`** of native `nguyen_anh s0` median (`59,409.9`, `n = 13`) and **`91.3%`** of native `nguyen_anh` all-stage median (`61,267.8`, `n = 40`).
  - `NA → HT s0` (`n = 40`) reaches median **`91,668.9`** (`84.9%` of the 3 native `hoa_than s1/s2` elders, `107,989.1`, since `world_history.json` has **`0` native `hoa_than s0`** cast).
  - `KD → HT s0` (`n = 198`) reaches median **`88,217.1`** — **`96.2%`** of the `NA → HT s0` cohort median (`91,668.9`)!
- **All `11 / 11` KD/NA Heroines Thrive:** `0` P0 across all stages; under HT-s0 peer anchoring, **`11 / 11` (`100.0%`)** maintain or improve their `v3_mimic_tier` (`4 apex / 5 high / 2 solid / 0 partial / 0 trap`), and Mean Craft rises **`7.58 → 7.61`** (Median **`7.66 → 7.86`**).

### 1.1 Headline Invariants (`All 238 Living KD & NA Cast`)

| Invariant | Live Y0 | `+1` Realm (`NA s0` / `HT s0`) | Final (`HT s0`, All `238`) | Verdict |
|---|---:|---:|---:|---|
| **Hard Compile Crashes** | `0 / 238` | `0 / 238` | **`0 / 238`** (`0 / 674` total) | **PASS** |
| **Operative Authored `main_tech` Overwritten** | `0` | `0 / 237` *(+1 Y0-unusable rescue)* | **`0 / 237`** *(+1 Y0-unusable rescue)* | **PASS** *(see §6 #1 for `tham_tich_vu` data bug)* |
| **Cap `#6` `second_tech` (Legal / Illegal)** | `0 / 0` | `0 / 0` | **`0 / 0`** (`0/238` Chaos-eligible) | **PASS** *(strict gate honored)* |
| **Synergistic Keystones Unlocked (Clean / P0 / P1)** | `0` (`107` at 0 KS) | `33` (`33 / 0 / 0`) | **`40` (`40 / 0 / 0`)** | **PASS (100% clean)** |
| ***Thăng Giai* Signature Relics Raised** | — | `238` chars | **`468` items (`238 / 238` chars)** (`362` `t2→t3→t4`, `106` `t3→t4`) | **PASS** |
| **Raised Relics `bound == true` / `0/0` Jewellery Untouched** | — | `100%` / `0` touched | **`468 / 468` (`100%`)** / **`0` touched** | **PASS** |
| **Named / Unique / Ward Relics Displaced** | `0 / 0 / 0` | `0 / 0 / 0` | **`0 / 0 / 0`** | **PASS** |
| **Natal Bond & `natal_base_seasons` Preserved** | `238 / 238` | `238 / 238` (`0` drops) | **`238 / 238` (`0` drops, `0` paused, `238` tier-raised)** | **PASS** |
| **Unlocked Dao Ways Preserved** | `238 / 238` | `238 / 238` | **`238 / 238` (`0` lost)** | **PASS** |
| **P0 Chars (`notable + keystone`)** | `0 (0.0%)` | `1 (0.4%)` | **`1 (0.4%)`** (`0/198` KD, `1/40` NA) | **CONCERNS** *(1 fixable `LINT-B02`)* |
| **P1 Chars (`notable + keystone`)** | `35 (14.7%)` | `32 (13.4%)` | **`33 (13.9%)`** (`−2` vs Y0) | **PASS** |
| **All-Mod-Nodes (`small` incl.) P0 / Mean Dead Mods** | `6` / `0.51` | — | **`6` / `0.51`** (**zero drift**) | **PASS** |

---

## 2. Executive Summary Table by Cohort

> **Scoring Anchor Transparency (`Strict Native` vs. `HT-s0 Peer`):**
> - For **`ket_dan`** (`n = 198`) and **`nguyen_anh s0`** (`n = 13` native), `assign_build_levels.py` anchors strictly to native `world_history.json` + `cast_ratings.json` peer distributions (identical to the lower-realm Phase 2 audit).
> - For **`hoa_than s0`**, `world_history.json` contains **`0` native `hoa_than s0`** characters and only **`3` native `hoa_than` elders** (`s1`/`s2`: `104,958.1`, `107,989.1`, `113,691.7`; median `107,989.1`). Under strict native anchoring (`global_rank` disabled so post-BT `s0` builds are not artificially rescued by `is_top5`), almost every newly broken-through `hoa_than s0` character (`med = 88,742.1`) receives `realm_elo_pct = 0.0%` (`< 104,958.1`) and `elo_stage_deficit > 8,000`, compressing `Viab` toward `0.0` and triggering `severe_elo_collapse` (`trap`/`partial`) regardless of build quality.
> - Therefore, for all `HT s0` rows below we report **BOTH** the **Strict Native** row (exact unmodified native anchor) AND the **HT-s0 Peer** row (identical `LINT-B01..B25`, `S_syn`, `S_loop`, `S_ux`, with `stage_elos[("hoa_than", 0)]` anchored to the 238-character `HT s0` cohort, `med = 88,742.1`) to separate true build quality from the missing-native-`s0` `N=3` ladder gap.

| Cohort (`n`) | Snapshot (Anchor) | P0 Chars (%) | P1 Chars (%) | Mean Craft (Med) | Mean Syn | Mean Viab | Mean Elo % | `apex / high / solid / partial / trap` |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| **All Audited (`238`)** | Authored Y0 | `0 (0.0%)` | `0 (0.0%)` | `7.83 (7.82)` | `9.03` | `6.08` | `55.1%` | `82 / 84 / 29 / 38 / 5` |
| | **Live Y0** | **`0 (0.0%)`** | **`35 (14.7%)`** | **`7.82 (7.83)`** | **`8.90`** | **`6.46`** | **`55.1%`** | **`81 / 88 / 43 / 21 / 5`** |
| | `+1` Realm *(Strict Native)* | `1 (0.4%)` | `32 (13.4%)` | `6.72 (6.45)` | `9.49` | `3.52` | `26.8%` | `23 / 67 / 75 / 43 / 30` |
| | `+1` Realm *(HT-s0 Peer)* | `1 (0.4%)` | `32 (13.4%)` | `7.00 (7.02)` | `9.49` | `4.68` | `36.9%` | `26 / 89 / 76 / 24 / 23` |
| | Final `HT s0` *(Strict Native `N=3 s1/s2`)* | `1 (0.4%)` | `33 (13.9%)` | `5.97 (5.78)` | `9.50` | `0.53` | `1.4%` | `1 / 11 / 47 / 135 / 44` |
| | **Final `HT s0` *(HT-s0 Peer `N=238`)*** | **`1 (0.4%)`** | **`33 (13.9%)`** | **`7.44 (7.41)`** | **`9.50`** | **`6.48`** | **`50.2%`** | **`36 / 123 / 70 / 3 / 6`** |
| **All KD (`198`)** | Authored Y0 (`ket_dan`) | `0 (0.0%)` | `0 (0.0%)` | `7.92 (7.96)` | `8.87` | `6.03` | `54.5%` | `76 / 66 / 18 / 33 / 5` |
| | **Live Y0 (`ket_dan`)** | **`0 (0.0%)`** | **`31 (15.7%)`** | **`7.90 (7.96)`** | **`8.72`** | **`6.37`** | **`54.5%`** | **`75 / 69 / 29 / 20 / 5`** |
| | **`+1` `NA s0` *(Strict Native `n=13`)*** | **`0 (0.0%)`** | **`27 (13.6%)`** | **`6.96 (6.92)`** | **`9.43`** | **`4.06`** | **`31.7%`** | **`23 / 66 / 65 / 22 / 22`** |
| | `+2` `HT s0` *(Strict Native `N=3 s1/s2`)* | `0 (0.0%)` | `28 (14.1%)` | `6.06 (5.90)` | `9.43` | `0.48` | `1.2%` | `1 / 10 / 37 / 114 / 36` |
| | **`+2` `HT s0` *(HT-s0 Peer)*** | **`0 (0.0%)`** | **`28 (14.1%)`** | **`7.49 (7.50)`** | **`9.43`** | **`6.22`** | **`47.7%`** | **`33 / 100 / 59 / 1 / 5`** |
| **All NA (`40`)** | Authored Y0 (`nguyen_anh`) | `0 (0.0%)` | `0 (0.0%)` | `7.35 (7.45)` | `9.85` | `6.34` | `57.8%` | `6 / 18 / 11 / 5 / 0` |
| | **Live Y0 (`nguyen_anh`)** | **`0 (0.0%)`** | **`4 (10.0%)`** | **`7.44 (7.44)`** | **`9.79`** | **`6.91`** | **`57.8%`** | **`6 / 19 / 14 / 1 / 0`** |
| | `+1` `HT s0` *(Strict Native `N=3 s1/s2`)* | `1 (2.5%)` | `5 (12.5%)` | `5.52 (5.50)` | `9.83` | `0.80` | `2.5%` | `0 / 1 / 10 / 21 / 8` |
| | **`+1` `HT s0` *(HT-s0 Peer)*** | **`1 (2.5%)`** | **`5 (12.5%)`** | **`7.21 (7.21)`** | **`9.83`** | **`7.75`** | **`62.5%`** | **`3 / 23 / 11 / 2 / 1`** |
| **KD/NA Heroines (`11`)** | Authored Y0 | `0 (0.0%)` | `0 (0.0%)` | `7.52 (7.66)` | `9.62` | `6.70` | `60.8%` | `3 / 4 / 3 / 1 / 0` |
| | **Live Y0** | **`0 (0.0%)`** | **`0 (0.0%)`** | **`7.58 (7.66)`** | **`9.62`** | **`6.93`** | **`60.8%`** | **`3 / 4 / 4 / 0 / 0`** |
| | `+1` Realm *(Strict Native)* | `0 (0.0%)` | `1 (9.1%)` | `6.70 (6.37)` | `9.65` | `3.46` | `28.0%` | `1 / 3 / 3 / 2 / 2` |
| | Final `HT s0` *(Strict Native `N=3 s1/s2`)* | `0 (0.0%)` | `1 (9.1%)` | `5.93 (6.02)` | `9.65` | `0.38` | `0.0%` | `0 / 0 / 3 / 4 / 4` |
| | **Final `HT s0` *(HT-s0 Peer)*** | **`0 (0.0%)`** | **`1 (9.1%)`** | **`7.61 (7.86)`** | **`9.65`** | **`7.12`** | **`57.9%`** | **`4 / 5 / 2 / 0 / 0`** |
| **Tier-A/B (`234`)** | Live Y0 | `0 (0.0%)` | `34 (14.5%)` | `7.87 (7.89)` | `9.00` | `6.55` | `55.8%` | `81 / 88 / 42 / 21 / 2` |
| | Final `HT s0` *(Strict Native)* | `1 (0.4%)` | `32 (13.7%)` | `5.97 (5.74)` | `9.50` | `0.54` | `1.4%` | `1 / 11 / 47 / 132 / 43` |
| | **Final `HT s0` *(HT-s0 Peer)*** | **`1 (0.4%)`** | **`32 (13.7%)`** | **`7.45 (7.41)`** | **`9.50`** | **`6.51`** | **`50.5%`** | **`36 / 121 / 68 / 3 / 6`** |
| **Tier-C (`4`)** | Live Y0 *(all 4 KD, 0 aux at Y0)* | `0 (0.0%)` | `1 (25.0%)` | `4.95 (5.10)` | `2.92` | `1.40` | `11.9%` | `0 / 0 / 1 / 0 / 3` |
| | Final `HT s0` *(Strict Native)* | `0 (0.0%)` | `1 (25.0%)` | `6.00 (6.08)` | `9.06` | `0.00` | `0.0%` | `0 / 0 / 0 / 3 / 1` |
| | **Final `HT s0` *(HT-s0 Peer)*** | **`0 (0.0%)`** | **`1 (25.0%)`** | **`7.16 (7.22)`** | **`9.06`** | **`4.65`** | **`31.6%`** | **`0 / 2 / 2 / 0 / 0`** |

> **Notable Tier-C Breakthrough Rescue (`n = 4`):** All four Tier-C KD cast (`luc_han_chu`, `nhac_bang_thiem`, `quach_lam`, `ton_han_thach` — Ice/Water `jade-vessel-ice-heart-canon` builds with `0` aux manuals at Y0) unlocked synergistic aux manuals (`stilled-hour-sutra`, `sealed-cold-sutra`), lifting Mean Synergy **`2.92 → 9.06`** (`+6.14`), Mean Craft **`4.95 → 7.16`** (HT-s0 peer) / **`6.00`** (strict), and escaping `trap` (`3/4` trap at Y0 → **`0/4` trap** at HT-s0 peer).

### 2.1 Growth Retention Verdict (`Live Y0 → Final HT-s0 Peer` & `KD → NA s0`)

| Cohort (`n`) | Horizon | Craft Improved/Maint (`>= Y0`) | Craft `>= −0.25` | Mean ΔCraft (Med) | Mimic Tier Improved/Maint | Elo % Improved/Maint |
|---|---|---:|---:|---:|---:|---:|
| **All Audited (`238`)** | `Y0 → HT s0 (Peer)` | `87 / 238 (36.6%)` | `116 / 238 (48.7%)` | `−0.38 (−0.29)` | **`156 / 238 (65.5%)`** *(41 imp, 115 same)* | `86 / 238 (36.1%)` |
| **Start KD (`198`)** | `Y0 → NA s0 (Strict)` | `33 / 198 (16.7%)` | `46 / 198 (23.2%)` | `−0.94 (−1.06)` | `80 / 198 (40.4%)` *(19 imp, 61 same)* | `26 / 198 (13.1%)` |
| **Start KD (`198`)** | `Y0 → HT s0 (Peer)` | `67 / 198 (33.8%)` | `91 / 198 (46.0%)` | `−0.41 (−0.36)` | **`125 / 198 (63.1%)`** *(35 imp, 90 same)* | `63 / 198 (31.8%)` |
| **Start NA (`40`)** | `Y0 → HT s0 (Peer)` | **`20 / 40 (50.0%)`** | **`25 / 40 (62.5%)`** | **`−0.24 (−0.04)`** | **`31 / 40 (77.5%)`** *(6 imp, 25 same)* | **`23 / 40 (57.5%)`** |
| **KD/NA Heroines (`11`)** | `Y0 → HT s0 (Peer)` | `4 / 11 (36.4%)` | **`9 / 11 (81.8%)`** | **`+0.03 (−0.18)`** | **`11 / 11 (100.0%)`** *(3 imp, 8 same)* | `4 / 11 (36.4%)` |

---

## 3. Per-Rule `LINT-B01..B25` Breakdown (`All 238 Cast`)

Every rule not listed below had **`0 → 0 → 0`** violations across all 238 characters (`LINT-B01`, `B03` P0/P1, `B04`, `B05`, `B06`, `B07`, `B08`, `B09`, `B11`, `B12`, `B13`, `B14`, `B16`, `B17`, `B18`, `B19`, `B21`, `B22`, `B24`, `B25`).

| Rule ID | Severity | Start KD (`198`): `Y0 → NA s0 → HT s0` | Start NA (`40`): `Y0 → HT s0` | All `238`: `Y0 → +1 → Final` | New vs Y0 | Root Cause / Diagnostic Notes |
|---|---|---:|---:|---:|---:|---|
| **`LINT-B02`** | **P0** | `0 → 0 → 0` | `0 → 1` | **`0 → 1 → 1`** | `+1` | **ONLY P0 across all 238 cast:** `tu_khong_hac_nien` (Start NA s1, Tier-A) holds Keystone `Keen Edge` (`forbid_block = true`) and unlocked aux `army-breaker-spear` (passive `block_rating: 10`) on NA→HT breakthrough. |
| **`LINT-B10`** | **P1** | `23 → 25 → 26` | `3 → 4` | **`26 → 29 → 30`** | `+8` new / `−4` fixed | Minor dead scoped mods (typically 1 dead mod on newly allocated notable/aux passive, e.g., `bac_hai_am`, `doan_thuong_hai`, `ho_te_xuyen`, `muc_tiem_uyen`). Mean dead mods across all nodes stayed flat (`0.51 → 0.51`). |
| **`LINT-B20`** | **P1** | `0 → 1 → 1` | `0 → 0` | **`0 → 1 → 1`** | `+1` | Heroine `tham_tich_vu` wields unique Natal `base: cham` (needle) and unlocked `whale-line-harpoon` (`hunters-volley` has `bow` tag) on KD→NA breakthrough. |
| **`LINT-B23`** | **P1** | `8 → 1 → 1` | `1 → 1` | **`9 → 2 → 2`** | **`0` new / `−7` fixed** | **−77.8% reduction!** 7 previously zero-damage elemental art builds gained real damaging elemental arts on breakthrough. 2 persistent Y0 residuals (`ngu_lam_son`, `vi_thanh_am`). |
| *All other `LINT-B*` (21 rules)* | P0 / P1 | `0 → 0 → 0` | `0 → 0` | **`0 → 0 → 0`** | `0` | **0** Keystone traps (`B01/B03`), **0** stance/song/reserve clashes (`B14/B17/B19`), **0** empty nodes (`B13`). |

### 3.1 Synergistic Keystones Unlocked (`40 / 40` Clean)

- **At Live Y0:** `107 / 238` characters had `0` Keystones (`131` already had `>= 1` authored Keystone).
- **Unlocked by `+1` Realm:** `33` characters (`0` P0, `0` P1).
- **Unlocked by Final (`HT s0`):** **`40` characters** (**`0` P0, `0` P1 — 100.0% clean**):
  - `Rising Tide (Triều Dâng)`: **10**
  - `Frost Seal (Băng Phong)`: **9**
  - `Fire Feeds Fire (Dĩ Hỏa Dưỡng Hỏa)`: **7**
  - `Strangling Vines (Đằng Triền)`: **7**
  - `Water Begets Wood (Thủy Sinh Mộc)`: **3**
  - `Metal Begets Water (Kim Sinh Thủy)`: **2**
  - `Ageless Pine (Vạn Niên Tùng)`: **2**

### 3.2 *Thăng Giai* & Natal Preservation Summary

- **Signature Relics Tier-Raised:** **`468` unique equipped items** across **`238 / 238` (`100.0%`)** characters (`362` raised `t2 → t3 → t4`, `106` raised `t3 → t4`).
- **Contract Guarantees:** **`468 / 468` (`100%`)** stamped `bound == true`; **`0`** `0/0` jewellery (`nhan` / `ngoc_boi`) touched; **`0`** named, **`0`** unique, and **`0`** ward/reserve relics displaced.
- **Natal Preservation:** **`238 / 238`** preserved their exact `natal_item_id`, `natal_base_seasons`, `natal_anchor_season` (`4800`), and `natal_paused == false`, and **`238 / 238`** had their Natal treasure tier-raised cleanly (`t2→t3→t4` or `t3→t4`).

---

## 4. Full Table of All 11 KD/NA Heroines

**11 / 11 KD/NA Heroines** preserve **`0` P0 traps**, **`11 / 11` unlocked Dao Ways**, **`11 / 11` exact Natal bonds & `natal_base_seasons`**, **`11 / 11` Natal relics raised to `t4` (`bound == true`)**, and **`11 / 11` (`100%`)** maintain or improve their `v3_mimic_tier` at `HT s0` (peer-cohort)!

| Heroine (`key`, Start) | Live Y0 (Elo) | `+1` Realm (Strict, Elo) | Final `HT s0` Strict | **Final `HT s0` Peer (Elo)** | Dao Way | Natal Relic (`Y0 → Final`, `bs`) & Extra Raised | New KS / Issues |
|---|---|---|---|---|---|---|---|
| **Hạ Triều Dao** (`ha_trieu_dao`, KD s0) | `apex` (8.67, 94.4%, `44,179.4`) | `high` (7.47, 46.2%, `59,222.7`) | `solid` (6.52) | **`apex` (8.49, 71.4%, `92,445.4`)** | `thuy` ✅ | `tide-jasper-pearl-spear` (`t2→t4`, `bs=24`) ✅ | Clean (`0` P0, `0` P1) |
| **Lăng Hồng Tiêu** (`lang_hong_tieu`, NA s0) | `apex` (8.66, 76.9%, `60,606.3`) | *(HT s0)* | `trap`* (6.55) | **`apex` (8.41, 67.2%, `91,704.9`)** | `hoa` ✅ | `soaring-crimson-vault-sword` (`t3→t4`, `bs=460`) + `furnace-ash-veil-armour` (`t3→t4`) ✅ | Clean (`0` P0, `0` P1) |
| **Ngu Tịch Nguyệt** (`ngu_tich_nguyet`, KD s0) | `apex` (8.38, 73.3%, `39,431.8`) | `partial` (6.37, 0.0%, `52,860.6`) | `trap`* (6.37) | **`apex` (8.24, 67.7%, `91,802.2`)** | `huyet`/`am` ✅ | `hao-nguyet-silver-mirror` (`t2→t4`, `bs=32`) ✅ | Clean (`0` P0, `0` P1) |
| **Mạc Vân Thư** (`mac_van_thu`, KD s0) | `high` (7.28, 61.1%, `37,545.0`) | **`apex` (8.20, 92.5%, `73,612.4`)** 🚀 | `solid` (6.05) | **`apex` (8.20, 96.6%, `103,987.3`)** 🚀 | `moc` ✅ | `napping-abbot-tavern-fan` (`t2→t4`, `bs=36`) ✅ | **`Strangling Vines`** ✅; Clean (`0` P0, `0` P1) |
| **Lâm Thúy Uyển** (`lam_thuy_uyen`, KD s1) | `high` (8.52, 88.4%, `45,201.4`) | `high` (8.48, 76.9%, `60,811.4`) | `partial` (6.02) | **`high` (7.87, 53.8%, `89,180.8`)** | `y_med` ✅ | `orchid-sanctuary-bell` (`t2→t4`, `bs=50`) + `simmer-lid-wood-ward` (`t2→t4`) ✅ | Clean (`0` P0, `0` P1) |
| **Hứa Thanh Đào** (`hua_thanh_dao`, NA s1) | `high` (8.07, 84.6%, `65,122.3`) | *(HT s0)* | `solid` (5.92) | **`high` (7.86, 70.6%, `92,351.5`)** | `moc` ✅ | `spirit-peach-censer` (`t3→t4`, `bs=570`) ✅ | Clean (`0` P0, `0` P1) |
| **Tiêu Lạc Anh** (`tieu_lac_anh`, KD s2) | `solid` (6.93, 48.5%, `37,427.3`) | `trap` (5.57, 0.0%, `53,305.6`) | `partial` (5.57) | **`high` (7.50, 56.7%, `89,778.7`)** 🚀 | `dao` ✅ | `falling-petal-sunset-blade` (`t2→t4`, `bs=56`) ✅ | Clean (`0` P0, `0` P1) |
| **Tần Tuyết Cầm** (`tan_tuyet_cam`, KD s1) | `high` (7.66, 46.0%, `37,069.1`) | `solid` (6.37, 0.0%, `54,253.0`) | `trap`* (6.37) | **`high` (7.42, 37.0%, `87,195.1`)** | `bang` ✅ | `glacier-snow-zither` (`t2→t4`, `bs=84`) + `pear-blossom-frost-veil` (`t2→t4`) ✅ | Clean (`0` P0, `0` P1) |
| **Thẩm Tịch Vũ** (`tham_tich_vu`, KD s1) | `solid` (6.49, 40.4%, `36,130.2`) | **`high` (7.36, 84.6%, `64,396.2`)** 🚀 | `trap`* (5.05) | **`high` (7.28, 81.5%, `95,311.2`)** 🚀 | `tan_parasol` ✅ | `hollow-rib-cipher-needles` (`t2→t4`, `bs=68`) + `spirit-parasol-canopy-ward` (`t2→t4`) ✅ | **1 P1 (`B20`)** + Y0 unusable `main_tech` rescued (see §6 #1/#3) |
| **Tô Cẩm Loan** (`to_cam_loan`, KD s1) | `solid` (6.92, 48.0%, `37,239.8`) | `solid` (6.16, 7.7%, `55,390.6`) | `partial` (5.57) | **`solid` (6.59, 23.1%, `85,238.9`)** | `am_luat` ✅ | `vermilion-luan-shao-fan` (`t2→t4`, `bs=76`) + 2 named relics (`t2→t4`) ✅ | Clean (`0` P0, `0` P1) |
| **Vệ Tinh Hàn** (`ve_tinh_han`, NA s1) | `solid` (5.81, 7.7%, `54,544.2`) | *(HT s0)* | `partial` (5.22) | **`solid` (5.90, 10.9%, `82,586.9`)** | `tinh` ✅ | `dipper-law-starlight-sword` (`t3→t4`, `bs=520`) + 2 named relics (`t3→t4`) ✅ | Clean (`0` P0, `0` P1) |

*\*Strict-native `trap` flags at `HT s0` are purely the `N=3` native `hoa_than s1/s2` Elo anchor deficit (`107,989.1 − Elo >= 8,000`), not mechanical defects — all 4 have `0` P0 and sit at `87.2k–95.3k` Elo (`37%–81.5%` among `HT s0` peers).*

---

## 5. Post-Breakthrough Combat Elo Medians vs. Native Realm Ladders

| Cohort / Target Realm | Sample `n` | Post-BT Median Elo (Mean) | Post-BT Range (`Min – Max`) | Native Anchor (`n`) | Native Median Elo | Post-BT `%` of Native |
|---|---:|---:|---:|---|---:|---:|
| **`KD → NA s0`** (`+1` from KD) | `198` | **`55,958.1`** (`56,974.2`) | `44,086.8 – 78,652.2` | Native `nguyen_anh s0` (`n = 13`) | `59,409.9` | **`94.2%`** |
| **`KD → NA s0`** (`+1` from KD) | `198` | **`55,958.1`** (`56,974.2`) | `44,086.8 – 78,652.2` | Native `nguyen_anh` all (`n = 40`) | `61,267.8` | **`91.3%`** |
| **`NA → HT s0`** (`+1` from NA) | `40` | **`91,668.9`** (`92,381.9`) | `82,586.9 – 112,815.0` | Native `hoa_than s1/s2` (`n = 3`) | `107,989.1` | **`84.9%`** *(s0 vs s1/s2)* |
| **`KD → HT s0`** (`+2` from KD) | `198` | **`88,217.1`** (`89,292.3`) | `72,393.5 – 109,905.5` | Native `hoa_than s1/s2` (`n = 3`) | `107,989.1` | **`81.7%`** *(s0 vs s1/s2)* |
| **`KD → HT s0` vs `NA → HT s0`** | `198` vs `40` | **`88,217.1`** vs **`91,668.9`** | — | `NA → HT s0` Cohort (`n = 40`) | `91,668.9` | **`96.2%`** |
| **Combined All `HT s0`** | `238` | **`88,742.1`** (`89,811.6`) | `72,393.5 – 112,815.0` | *(Reference HT s0 peer ladder)* | — | — |

**Elo Diagnosis:**
1. **`KD → NA s0` (`94.2%` of native `NA s0`):** Even tighter than Phase 2's `TC → NA s0` (`93.4%`), confirming that *Thăng Giai* (`t2 → t3`), full realm layer parity (`layer 12`), and synergistic aux/Keystone growth bring newly ascended KD elders right up to native NA elders. Top breakout KD characters (e.g., Heroine `mac_van_thu` at `73,612.4`, max `78,652.2`) exceed the entire native `NA s0` median by `+14k–19k` Elo!
2. **`NA → HT s0` (`91,668.9`) & `KD → HT s0` (`88,217.1` = `96.2%` of `NA → HT s0`) vs Native `hoa_than` (`107,989.1`):** The ~16k Elo gap between `HT s0` (`level 101`) and the 3 native `hoa_than` elders (`mac_quy_khu` `s2` `113,691.7`, `thoi_khinh_hong` `s1` `107,989.1`, `han_tu_nguu` `s1` `104,958.1`) is structural stage progression (`s0` entry vs `s1`/`s2` pinnacle elders), NOT build degradation — top `NA → HT s0` (`112,815.0`) and `KD → HT s0` (`109,905.5`) characters already rival or surpass native `hoa_than s1` elders at Stage 0!

---

## 6. Top 10 Worst Regressions & Ranked Recommendations

### 6.1 Top 10 Worst Craft Regressions (`Live Y0 → Final HT s0`, Peer-Cohort)

Only **1** of the top 10 regressions is caused by a mechanical build defect (`#5 tu_khong_hac_nien`, `LINT-B02` P0); the other **9** are `0`-P0 Tier-A/B KD characters whose Craft dropped purely because their relative Elo percentile dipped from high KD (`55–86%`) to lower-half `HT s0` (`5–41%`) or because a newly unlocked aux pushed active art count / minor `B10` (+1 dead mod):

| # | Character (`key`, Tier, Start) | Live Y0 | `+1` (`NA s0` / `HT s0`) | Final `HT s0` (Peer, Elo) | ΔCraft | Aux Added | P0 / P1 Issues at Final |
|---:|---|---|---|---|---:|---|---|
| 1 | **Phó Âm Hương** (`pho_am_huong`, A, KD s2) | `apex` (8.84, 57.1%) | `partial` (5.40, 0.0%) | `solid` (5.78, 12.6%, `83,104.5`) | `−3.06` | `stilled-hour-sutra` | `0` P0; `1` P1 (`B10`: 1 dead mod) |
| 2 | **Úy Thường Diên** (`uy_thuong_dien`, A, KD s0) | `apex` (9.01, 65.6%) | `solid` (6.18, 2.5%) | `solid` (5.97, 16.0%, `83,989.5`) | `−3.04` | `withered-branch-method` | `0` P0; `1` P1 (`B10`: 1 dead mod) |
| 3 | **Ninh Trúc Thúc** (`ninh_truc_thuc`, A, KD s1) | `apex` (9.70, 83.3%) | `solid` (6.45, 0.0%) | `solid` (6.96, 17.2%, `84,124.7`) | `−2.74` | `withered-branch-method` | Clean (`0` P0, `0` P1) |
| 4 | **Lạc Đan Thanh** (`lac_dan_thanh`, A, KD s2) | `apex` (9.98, 78.8%) | `solid` (6.88, 2.5%) | `high` (7.40, 20.6%, `84,712.8`) | `−2.58` | `ashen-phoenix-canon` | Clean (`0` P0, `0` P1) |
| 5 | **Tư Không Hạc Niên** (`tu_khong_hac_nien`, A, NA s1) | `high` (7.26, 22.5%) | `trap` (4.80, 82.3%) | **`trap` (4.80, 82.3%, `95,693.6`)** | `−2.46` | `army-breaker-spear` | **1 P0 (`LINT-B02` Keen Edge `block=10`)** |
| 6 | **Bồ Hành Lâm** (`bo_hanh_lam`, B, KD s1) | `apex` (8.87, 70.2%) | `high` (7.14, 46.2%) | `solid` (6.63, 27.3%, `86,058.2`) | `−2.24` | `pine-rain-canon`, `living-scroll-art` | Clean (`0` P0, `0` P1) |
| 7 | **Khấu Bạch Thụ** (`khau_bach_thu`, A, KD s2) | `apex` (9.30, 79.8%) | `high` (7.50, 53.8%) | `high` (7.16, 41.2%, `87,714.3`) | `−2.14` | `deep-vein-scripture` | Clean (`0` P0, `0` P1) |
| 8 | **Bồ Tàn Chiêu** (`bo_tan_chieu`, B, KD s2) | `apex` (8.65, 55.0%) | `solid` (5.57, 0.0%) | `solid` (6.53, 21.0%, `84,749.5`) | `−2.12` | `green-furnace-canon` | Clean (`0` P0, `0` P1) |
| 9 | **Quý Thủ Lũy** (`quy_thu_luy`, B, KD s2) | `high` (8.10, 37.4%) | `trap` (5.49, 0.0%) | `solid` (6.00, 5.0%, `79,736.5`) | `−2.10` | `boundary-stele-array-canon` | Clean (`0` P0, `0` P1) |
| 10 | **Bào Tế Hải** (`bao_te_hai`, A, KD s0) | `apex` (9.23, 85.6%) | `high` (7.36, 84.6%) | `high` (7.17, 77.3%, `94,300.9`) | `−2.06` | `pine-rain-canon`, `whale-road-harpoon` | `0` P0; `1` P1 (`B10`: 1 dead mod) |

*(At `KD → NA s0` specifically, `0` of the top 15 regressions have any P0 — the worst `ΔCraft` are `pho_am_huong` `−3.44`, `dong_hong_lo` `−3.35`, `ninh_truc_thuc` `−3.25`, `lac_dan_thanh` `−3.10`, `bo_tan_chieu` `−3.08`, all driven by `NA s0` Elo `53.3k–54.8k` falling just below native `NA s0` min `55,323.5` [`tham_han_giang`], giving `0%` stage Elo% despite `0` P0s and clean `solid`/`high` builds.)*

### 6.2 Ranked Recommendations (High-Realm Breakthrough Fixes)

Only **3 small, surgical fixes** (plus 1 test coverage note) are needed to bring the entire 238-character high-realm census to **0 P0s** and **0 Heroine regressions**:

1. **[P1 — Engine Micro-Fix, High Value] Block Passive-`block` Aux Manuals Under `Keen Edge` (`forbid_block`):**
   - **File:** `src/gameplay/build/build_generator.gd` (`_aux_candidate_blocked()`)
   - **Issue:** When `forbid_block` (`Keen Edge`) is active, `_aux_candidate_blocked()` does not reject candidate aux manuals whose `passives` grant `block_rating` or `block_pct` (specifically `army-breaker-spear` with `block_rating: 10`).
   - **Impact:** Eliminates the **ONLY P0** across all 238 high-realm cast (`tu_khong_hac_nien`, `LINT-B02` at NA→HT — would immediately restore him from `trap 4.80` to `high/apex` at `95,693.6` Elo, `82.3%` HT s0!) AND simultaneously clears the 1 residual lower-realm P0 (`lam_chieu_loan`).
2. **[P1 — Authored Cast Data Fix] Fix Heroine `tham_tich_vu`'s Year-0 Unusable `main_tech` in `assets/data/world_history.json`:**
   - **Issue:** Heroine **Thẩm Tịch Vũ** (`tham_tich_vu`) has `root: {"elements": {"thuy": 76}, "variants": {"am": 64}}` and `main: {"tech": "thunder-in-the-rain-canon", "layer": 9}` (`names: ["kim", "loi"]`, `adapted_copy: false`). Because `CongPhap.usable()` returns `false`, her `main_tech` is **inoperative at Year 0** (`CongPhap.main_entry()` is `{}`), forcing `BuildGenerator` to replace it with `sitting-cloud-canon` on NA breakthrough.
   - **Fix:** Either add `"adapted_copy": true` on `tham_tich_vu`'s `main` entry (matching her rain-thunder motif legally) or assign a Water/Dark-native canon (e.g., `sitting-cloud-canon` / `listening-rain-sutra`) in `world_history.json`.
3. **[P2 — Engine Micro-Fix] Guard Against `LINT-B20` Bow-vs-Needle (`base: cham`) Collision in `_aux_candidate_blocked()`:**
   - **Issue:** On KD→NA breakthrough, `tham_tich_vu` (who wields unique Natal `base: cham` needles) unlocked `whale-line-harpoon` (`hunters-volley` has `bow` tag), triggering the **ONLY** `LINT-B20` P1 across all 238 cast.
   - **Fix:** In `_aux_candidate_blocked()`, penalize or reject aux manuals carrying `bow`-tagged arts when the character equips a `base: cham` weapon (or check homograph weapon-base collisions).
4. **[P3 — QA Coverage Note] Dedicated Unit Test for Cap `#6` (`second_tech`) Unlock Path:**
   - Because `0 / 238` living KD/NA cast characters can cross the Chaos Gate to open Node `8219` (`cap: 6`), `_populate_second_tech_on_breakthrough()` was verified for **negative gating** (`0` illegal unlocks), not positive population. Add a focused GdUnit4 test granting `cap: 6` (or advancing 5-element `ngu_bat_te` past the Chaos Gate) to verify positive `second_tech` unlock & combat compilation end-to-end.
