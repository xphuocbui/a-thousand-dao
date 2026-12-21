# Cycle 10 (Wave 10B) Consolidated Final Verification Gate Report — Living World Grand-Sim v2 (2026-12-21)

- **Date:** 2026-12-21
- **Branch:** `t3/living-world-grand-sim-depth`
- **`git_head`:** `e8d08844125f5b55b07dd157e2a816c226d19b3c`
- **`git_write_tree` (staged index):** `5fd21bde97ffe7183826e3a897bbad7ca800db51` (mismatches across artifacts: **`0`**)
- **`git_diff_sha256` (full working-tree diff):** `DBCF6580340226FD62B421043488742AAFC226D742972D9B8BDE67511215C0D1`
- **Overall Mechanical Verdict:** **`CONCERNS`** *(ANY `CONCERNS` or `FAIL` row prevents `PASS`; zero relabelling.)*
- **Tracked Clean-Checkout Reports Dir:** `production/qa/evidence/grand-sim-v2/cycle10-reports/`
- **Tracked SHA-256 Manifest:** `production/qa/evidence/grand-sim-v2/cycle10-verification-manifest.json`
- **Native Cores (`0` MinGW runtime deps):**
  - `world_core` debug: `2,334,720 B` · SHA-256 `C5337D1375F8D60FF529A187E872739DF256F67FF4FD9BC0649024BA9FFE0437`
  - `world_core` release: `2,497,536 B` · SHA-256 `19F34FF92CF13E5FD0C01AB57D4E6312A29BE8D3A6C7ED18E9E15EA3543E6789`
  - `fight_core` release: `2,161,152 B` · SHA-256 `6EF7CB46A80AD5A025DB49FDC697D91F6A23F4ED199C262AB0288109DFB204EE`

## 1. Mechanical Gate Summary Table

| # | Gate | Target | Cycle 10 Result | Verdict |
|---|---|---|---|---|
| 0 | **Same-Tree Guarantee** | `0` `git_write_tree` mismatches (repo-context) | `0` mismatches across `23/23` repo artifacts (`5fd21bde97ff`; `release-smoke` ran in no-`.git` temp export dir -> `unknown`) | **PASS** |
| 1 | **CI Gate Trio** | `0/0/0` (`run_l10n_ci`, `prose_tokens`, `registry.sh`) | `0/0/0` — L10N LAUNCH CI GATE PASS: C_ui(vi/en)=1.0000/1.0000 (4992 keys) | C_data_P0(vi/en)=1.0000/1.0000 (13603 recs) | C_data_P1(vi/en)=1.0000/1.0000 (7091 recs) | K_collision=0 | world_history_bare_hv=0/1011 | data_bin_l10n_bytes=0 | preset1_ok=True | G_tofu=0 H_ratio=[1.4375,1.5000] bbox_clips=0 | violations=0 | **PASS** |
| 2 | **26-Suite GdUnit4 Sweep** | `26/26` PASS (`--jobs 8`) | `== PASS: 357 cases across 26 units in 8 buckets (jobs=8) | wall 133.9s | serial-sum 832.2s | speedup 6.22x | slowest B04 133.9s (tests/unit/session/grand_sim_query_and_autopause_test.gd (+3 more)) ==` (wall `134.0s`) | **PASS** |
| 3 | **Headless UI Crawl (`crawl_ui.gd`)** | `text/layout/runtime/orphan/vi_in_en = 0` | `1105` screens, `text=1322, layout=0, runtime=0, orphan=0, vi_in_en=1322` | **CONCERNS** |
| 4a | **Phase 2 Macro & `era2_distinct_count` (Archetypes)** | `20/20` P2; `era2_distinct_count >= 3` | `20/20` `P2=T`; **`era2_distinct_count = 5`** (demon_tide, golden_trade, immortal_ascendance, waning_qi, warring_sects) | **PASS** |
| 4b | **4-Seed Preset Authority (`Kendall τ`)** | `τ = 1.000` on `16/16` series (`11,23,37,71`) | `15/16` series `τ = 1.000` | **CONCERNS** |
| 4c | **KD Equilibrium (`200y` + `400y`)** | `KD` within `±10%` of `220` | `20/20` inside `±10%` | **PASS** |
| 4d | **Save/Reload Bit-Identity (`4 × 20 = 80`)** | `80/80` `T/T` | **`73/80` `T/T`** (`lvr=73/80`, `r2r=80/80`) | **CONCERNS** |
| 4e | **Biography Relationship Integrity** | `0×6` across all bios | `31,372` bios: `ov=0, dup=3, sd=0, swd=0, swsp=0, rem=0` | **CONCERNS** |
| 4f | **`AC-NA-19` Distinct Milestone Kinds** | `p50 >= 6` on `20/20` runs | **`0/20` PASS** | **CONCERNS** |
| 4g | **Watched Gap (`<=25y`) & Per-50y `AC-OG-30` (`12–28`)** | `20/20` `wmax<=25y`; all full 50y windows `12–28` | `wmax<=25y`: `17/20`; Obs-200y `16`-watch all windows `12–28`: `False` | **CONCERNS** |
| 4h | **HT Turnover, Hegemon Changes & Cataclysmic Cap** | Std 6 seeds: `ht_turn>=2`, `heg>=1`; cat `ratio<=4.5` | Std `ht_turn>=2`: `0/6`; Std `heg>=1`: `6/6`; cat max ratio: `2.14` | **CONCERNS** |
| 4i | **Prose Lints & Semantic Ledger Audit** | `lint=0`, `sem=0` | `lint=2`, `sem=15` (`sect=0, fm=0, bcd=0`) | **CONCERNS** |
| 4j | **Save-Size Budget (`<= 45.0 MiB` UTF-8, incl. `Y1600`)** | All checkpoints `<= 45.0 MiB` | `20/20` runs `<= 45.0 MiB`; max overall `43.25 MiB`; `Y1600` `43.25 MiB` | **PASS** |
| 4k | **Expanded `--god-rollback-soak` (25+10+8s+evict)** | `25/25 + 10/10 + batch + 3-slot eviction` | `all_ok=True`, `decrees=25/25`, `seeds=10/10`, `batch=True`, `evict=True`, `max_gap=6.868503987789154e-09`, `orphans=0` | **PASS** |
| 4l | **Mortal Mode Succession (`mortal-seed11-200y`)** | `mortal_successions >= 1` | **`mortal_successions = 3`** (`played=800`, `post_death=0`, `heirs_at_death=6`, `karma=0`) | **PASS** |
| 5 | **30 Live Vulkan Forward+ PNGs** | `30/30` fresh, `stale=0`, `occ=0`, `vi_leaks=0` | `pngs=30`, `stale=0`, `occ_nonzero=False`, `vi_nonzero=False` | **PASS** |
| 6a | **`[preset.1]` Windows Release Export & PCK Audit** | `ok=true`, `failures=0`, `stock_exit=1` | `ok=True`, `files=17905`, `bytes=2833208225`, `stock_exit=1` | **PASS** |
| 6b | **Release Smoke (`release_template`)** | `AC-OG-25`; late `>=4.5 s/s`, `p99<=250ms`, RSS `<=2.2 GiB` | `AC-OG-25=4.26 s/s` (`ov=48/50`); late `3.34 s/s`, `p99=402.4ms`; RSS `Y1201=1368.2` -> `Y1400=2808.7 MB` | **CONCERNS** |

## 2. All 20 Fresh Wave 10B Soak Runs

| Run | Hash | `sr/r2r` (`l/r`) | `P2` | Wars/Shat/Sch/Ruins | Heg Ch (`maxR`) | Era #2 | `KD (drift%)` | `NA / HT` (`htT`) | `AC-NA-19` (`p50/mean`) | `W_max` | `ms%` | Lints | Rel (`ov/dup/sd/swd/swsp/rem`) | `sem` (`s/fm/bcd`) | Max UTF-8 MiB |
|---|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `cycle10-standard-seed11-200y` | `78d2ba03b170` | `4/4` (`4/4`) | `T` | `26/5/7/27` | `4` (`1.11`) | `waning_qi` | `221 (+0.5%)` | `45-56 / 3-5` (`1`) | `F` (`5.0/4.84`) | `12.00y` | `21.2%` | `0` | `0/0/0/0/0/0` | `1` (`0/0/0`) | `37.99` |
| `cycle10-standard-seed11-400y` | `c45afd38dbd2` | `2/4` (`2/4`) | `T` | `76/12/12/64` | `4` (`1.59`) | `waning_qi` | `231 (+5.0%)` | `45-56 / 3-5` (`2`) | `F` (`5.0/4.45`) | `12.00y` | `20.1%` | `0` | `0/0/0/0/0/0` | `1` (`0/0/0`) | `43.25` |
| `cycle10-standard-seed23-200y` | `a71bdea9ce0b` | `4/4` (`4/4`) | `T` | `67/10/9/43` | `8` (`1.13`) | `golden_trade` | `204 (-7.3%)` | `46-59 / 4-5` (`0`) | `F` (`5.0/4.86`) | `13.50y` | `24.3%` | `0` | `0/0/0/0/0/0` | `1` (`0/0/0`) | `39.00` |
| `cycle10-standard-seed37-200y` | `f0913cda9695` | `4/4` (`4/4`) | `T` | `66/8/8/48` | `6` (`1.04`) | `immortal_ascendance` | `219 (-0.5%)` | `50-64 / 4-5` (`1`) | `F` (`5.0/4.90`) | `12.00y` | `25.1%` | `0` | `0/0/0/0/0/0` | `1` (`0/0/0`) | `38.77` |
| `cycle10-standard-seed41-200y` | `f9586286d83c` | `3/4` (`3/4`) | `T` | `59/6/8/27` | `7` (`1.13`) | `warring_sects` | `214 (-2.7%)` | `49-57 / 4-5` (`1`) | `F` (`5.0/4.89`) | `13.50y` | `26.6%` | `0` | `0/0/0/0/0/0` | `0` (`0/0/0`) | `37.73` |
| `cycle10-standard-seed53-200y` | `12880926c89a` | `4/4` (`4/4`) | `T` | `80/8/8/42` | `5` (`1.74`) | `demon_tide` | `201 (-8.6%)` | `46-57 / 4-5` (`0`) | `F` (`5.0/4.84`) | `12.00y` | `24.5%` | `0` | `0/0/0/0/0/0` | `0` (`0/0/0`) | `38.35` |
| `cycle10-standard-seed71-200y` | `be26e03f485c` | `4/4` (`4/4`) | `T` | `43/6/6/29` | `6` (`1.16`) | `warring_sects` | `208 (-5.5%)` | `48-57 / 4-5` (`0`) | `F` (`5.0/4.79`) | `12.50y` | `22.5%` | `0` | `0/0/0/0/0/0` | `2` (`0/0/0`) | `37.71` |
| `cycle10-mortal-seed11-200y` | `aa155d64db65` | `2/4` (`2/4`) | `T` | `59/10/9/53` | `8` (`1.33`) | `immortal_ascendance` | `216 (-1.8%)` | `50-66 / 4-6` (`1`) | `F` (`5.0/4.83`) | `12.50y` | `21.1%` | `0` | `0/1/0/0/0/0` | `0` (`0/0/0`) | `41.98` |
| `cycle10-peaceful_dao-seed11-200y` | `7d61b9b6e7f0` | `4/4` (`4/4`) | `T` | `0/0/4/3` | `2` (`1.50`) | `golden_trade` | `218 (-0.9%)` | `49-59 / 4-5` (`0`) | `F` (`5.0/4.96`) | `12.25y` | `28.3%` | `0` | `0/1/0/0/0/0` | `0` (`0/0/0`) | `37.39` |
| `cycle10-turbulent_jianghu-seed11-200y` | `50d395dfdc27` | `4/4` (`4/4`) | `T` | `142/16/16/85` | `17` (`1.26`) | `waning_qi` | `213 (-3.2%)` | `49-56 / 3-5` (`1`) | `F` (`5.0/4.73`) | `12.00y` | `26.7%` | `0` | `0/0/0/0/0/0` | `1` (`0/0/0`) | `40.26` |
| `cycle10-cataclysmic_chaos-seed11-200y` | `f664892d836a` | `4/4` (`4/4`) | `T` | `219/28/23/117` | `12` (`1.18`) | `demon_tide` | `211 (-4.1%)` | `44-55 / 2-5` (`2`) | `F` (`5.0/4.41`) | `10.00y` | `29.8%` | `0` | `0/0/0/0/0/0` | `1` (`0/0/0`) | `43.21` |
| `cycle10-peaceful_dao-seed23-200y` | `85827e82d7ee` | `3/4` (`3/4`) | `T` | `0/0/4/3` | `3` (`1.17`) | `golden_trade` | `221 (+0.5%)` | `49-65 / 4-5` (`0`) | `F` (`5.0/4.95`) | `13.50y` | `31.0%` | `0` | `0/0/0/0/0/0` | `1` (`0/0/0`) | `37.04` |
| `cycle10-turbulent_jianghu-seed23-200y` | `d714614d0472` | `3/4` (`3/4`) | `T` | `165/18/17/86` | `5` (`1.44`) | `demon_tide` | `210 (-4.5%)` | `48-62 / 4-5` (`0`) | `F` (`5.0/4.74`) | `10.75y` | `31.5%` | `0` | `0/0/0/0/0/0` | `0` (`0/0/0`) | `40.28` |
| `cycle10-cataclysmic_chaos-seed23-200y` | `8456570b3d85` | `4/4` (`4/4`) | `T` | `199/25/22/68` | `7` (`1.21`) | `demon_tide` | `221 (+0.5%)` | `46-57 / 4-5` (`1`) | `F` (`5.0/4.55`) | `10.50y` | `29.5%` | `0` | `0/0/0/0/0/0` | `0` (`0/0/0`) | `42.59` |
| `cycle10-peaceful_dao-seed37-200y` | `af24acf03ce1` | `4/4` (`4/4`) | `T` | `1/0/4/3` | `3` (`1.16`) | `golden_trade` | `221 (+0.5%)` | `50-64 / 4-5` (`0`) | `F` (`5.0/4.98`) | `13.00y` | `22.5%` | `0` | `0/1/0/0/0/0` | `2` (`0/0/0`) | `36.85` |
| `cycle10-turbulent_jianghu-seed37-200y` | `52c43ad690ad` | `4/4` (`4/4`) | `T` | `143/17/16/76` | `11` (`1.11`) | `warring_sects` | `226 (+2.7%)` | `48-62 / 3-5` (`2`) | `F` (`5.0/4.70`) | `11.50y` | `26.2%` | `0` | `0/0/0/0/0/0` | `1` (`0/0/0`) | `40.03` |
| `cycle10-cataclysmic_chaos-seed37-200y` | `7fc9ec0aa700` | `4/4` (`4/4`) | `T` | `194/27/22/102` | `8` (`2.14`) | `demon_tide` | `227 (+3.2%)` | `48-56 / 2-4` (`4`) | `F` (`5.0/4.44`) | `34.75y` | `26.7%` | `1` | `0/0/0/0/0/0` | `2` (`0/0/0`) | `42.61` |
| `cycle10-peaceful_dao-seed71-200y` | `985b4f709989` | `4/4` (`4/4`) | `T` | `0/0/4/3` | `2` (`1.40`) | `golden_trade` | `241 (+9.5%)` | `49-62 / 4-5` (`0`) | `F` (`5.0/4.92`) | `12.00y` | `24.7%` | `0` | `0/0/0/0/0/0` | `0` (`0/0/0`) | `36.88` |
| `cycle10-turbulent_jianghu-seed71-200y` | `b1a08e66e1d4` | `4/4` (`4/4`) | `T` | `155/21/16/66` | `8` (`1.78`) | `demon_tide` | `220 (+0.0%)` | `48-57 / 4-5` (`2`) | `F` (`5.0/4.70`) | `63.75y` | `23.1%` | `1` | `0/0/0/0/0/0` | `0` (`0/0/0`) | `39.87` |
| `cycle10-cataclysmic_chaos-seed71-200y` | `dc91a4782c11` | `4/4` (`4/4`) | `T` | `203/28/21/109` | `15` (`1.50`) | `demon_tide` | `213 (-3.2%)` | `43-51 / 4-5` (`1`) | `F` (`5.0/4.41`) | `63.75y` | `28.8%` | `0` | `0/0/0/0/0/0` | `1` (`0/0/0`) | `43.02` |

## 3. Explicit `era2_distinct_count` (Archetypes Across 6 Standard 200y Seeds)

- **`era2_distinct_count` = `5`** (`demon_tide`, `golden_trade`, `immortal_ascendance`, `waning_qi`, `warring_sects`)
- Mapping: `seed11` → `waning_qi`, `seed23` → `golden_trade`, `seed37` → `immortal_ascendance`, `seed41` → `warring_sects`, `seed53` → `demon_tide`, `seed71` → `warring_sects`

## 4. Explicit Per-Checkpoint Save Sizes (UTF-8 MiB / Gzip MiB / Load s, incl. `Y1600`)

| Run | Checkpoints (`Y0` .. `Y200`/`Y400`) |
|---|---|
| `cycle10-standard-seed11-200y` | `Y0_s0`: `19.30/2.85 MiB (0.90s)` · `Y60_s240`: `34.10/5.42 MiB (1.63s)` · `Y100_s400`: `36.40/5.80 MiB (1.79s)` · `Y180_s720`: `37.49/5.98 MiB (1.83s)` · `Y200_s800`: `37.99/6.03 MiB (1.73s)` |
| `cycle10-standard-seed11-400y` | `Y0_s0`: `19.30/2.85 MiB (0.91s)` · `Y60_s240`: `34.10/5.42 MiB (1.68s)` · `Y100_s400`: `36.40/5.80 MiB (1.68s)` · `Y200_s800`: `37.99/6.03 MiB (1.81s)` · `Y300_s1200`: `40.41/6.32 MiB (2.03s)` · `Y400_s1600`: `43.25/6.68 MiB (2.06s)` |
| `cycle10-standard-seed23-200y` | `Y0_s0`: `19.27/2.85 MiB (0.87s)` · `Y60_s240`: `34.34/5.46 MiB (1.54s)` · `Y100_s400`: `36.72/5.84 MiB (1.91s)` · `Y200_s800`: `39.00/6.13 MiB (2.05s)` |
| `cycle10-standard-seed37-200y` | `Y0_s0`: `19.25/2.85 MiB (0.91s)` · `Y60_s240`: `34.01/5.42 MiB (1.65s)` · `Y100_s400`: `37.09/5.91 MiB (1.77s)` · `Y200_s800`: `38.77/6.12 MiB (1.88s)` |
| `cycle10-standard-seed41-200y` | `Y0_s0`: `19.27/2.85 MiB (0.87s)` · `Y60_s240`: `34.03/5.43 MiB (1.64s)` · `Y100_s400`: `36.70/5.85 MiB (1.78s)` · `Y200_s800`: `37.73/5.97 MiB (1.87s)` |
| `cycle10-standard-seed53-200y` | `Y0_s0`: `19.24/2.85 MiB (0.93s)` · `Y60_s240`: `34.31/5.45 MiB (1.69s)` · `Y100_s400`: `36.92/5.89 MiB (1.71s)` · `Y200_s800`: `38.35/6.02 MiB (1.86s)` |
| `cycle10-standard-seed71-200y` | `Y0_s0`: `19.27/2.84 MiB (0.96s)` · `Y60_s240`: `34.11/5.44 MiB (1.82s)` · `Y100_s400`: `36.88/5.89 MiB (1.92s)` · `Y200_s800`: `37.71/5.96 MiB (1.92s)` |
| `cycle10-mortal-seed11-200y` | `Y0_s0`: `20.06/3.02 MiB (1.17s)` · `Y60_s240`: `36.29/6.02 MiB (1.95s)` · `Y100_s400`: `39.68/6.56 MiB (2.00s)` · `Y200_s800`: `41.98/6.88 MiB (2.00s)` |
| `cycle10-peaceful_dao-seed11-200y` | `Y0_s0`: `19.30/2.85 MiB (0.95s)` · `Y60_s240`: `33.87/5.39 MiB (1.65s)` · `Y100_s400`: `36.04/5.77 MiB (1.80s)` · `Y200_s800`: `37.39/5.95 MiB (1.89s)` |
| `cycle10-turbulent_jianghu-seed11-200y` | `Y0_s0`: `19.30/2.85 MiB (1.04s)` · `Y60_s240`: `35.07/5.56 MiB (1.86s)` · `Y100_s400`: `37.85/6.00 MiB (1.91s)` · `Y200_s800`: `40.26/6.33 MiB (1.96s)` |
| `cycle10-cataclysmic_chaos-seed11-200y` | `Y0_s0`: `19.30/2.85 MiB (0.96s)` · `Y60_s240`: `36.81/5.77 MiB (1.85s)` · `Y100_s400`: `38.83/6.08 MiB (2.78s)` · `Y200_s800`: `43.21/6.61 MiB (2.11s)` |
| `cycle10-peaceful_dao-seed23-200y` | `Y0_s0`: `19.27/2.85 MiB (0.94s)` · `Y60_s240`: `33.83/5.40 MiB (1.67s)` · `Y100_s400`: `36.11/5.79 MiB (1.72s)` · `Y200_s800`: `37.04/5.90 MiB (1.84s)` |
| `cycle10-turbulent_jianghu-seed23-200y` | `Y0_s0`: `19.27/2.85 MiB (0.94s)` · `Y60_s240`: `35.38/5.63 MiB (1.67s)` · `Y100_s400`: `38.18/6.04 MiB (1.90s)` · `Y200_s800`: `40.28/6.31 MiB (1.91s)` |
| `cycle10-cataclysmic_chaos-seed23-200y` | `Y0_s0`: `19.27/2.85 MiB (1.10s)` · `Y60_s240`: `36.54/5.72 MiB (1.82s)` · `Y100_s400`: `38.42/6.00 MiB (1.91s)` · `Y200_s800`: `42.59/6.54 MiB (2.21s)` |
| `cycle10-peaceful_dao-seed37-200y` | `Y0_s0`: `19.25/2.85 MiB (0.91s)` · `Y60_s240`: `33.86/5.38 MiB (1.82s)` · `Y100_s400`: `35.68/5.74 MiB (1.74s)` · `Y200_s800`: `36.85/5.86 MiB (1.73s)` |
| `cycle10-turbulent_jianghu-seed37-200y` | `Y0_s0`: `19.25/2.85 MiB (0.91s)` · `Y60_s240`: `35.54/5.64 MiB (1.93s)` · `Y100_s400`: `37.25/5.93 MiB (2.01s)` · `Y200_s800`: `40.03/6.27 MiB (1.83s)` |
| `cycle10-cataclysmic_chaos-seed37-200y` | `Y0_s0`: `19.25/2.85 MiB (0.89s)` · `Y60_s240`: `36.62/5.75 MiB (1.85s)` · `Y100_s400`: `38.82/6.07 MiB (1.86s)` · `Y200_s800`: `42.61/6.53 MiB (2.07s)` |
| `cycle10-peaceful_dao-seed71-200y` | `Y0_s0`: `19.27/2.84 MiB (1.20s)` · `Y60_s240`: `33.70/5.37 MiB (1.72s)` · `Y100_s400`: `36.04/5.79 MiB (1.49s)` · `Y200_s800`: `36.88/5.88 MiB (1.54s)` |
| `cycle10-turbulent_jianghu-seed71-200y` | `Y0_s0`: `19.27/2.84 MiB (1.03s)` · `Y60_s240`: `35.68/5.67 MiB (1.85s)` · `Y100_s400`: `37.44/5.97 MiB (1.90s)` · `Y200_s800`: `39.87/6.26 MiB (1.88s)` |
| `cycle10-cataclysmic_chaos-seed71-200y` | `Y0_s0`: `19.27/2.84 MiB (0.86s)` · `Y60_s240`: `36.31/5.69 MiB (1.83s)` · `Y100_s400`: `39.25/6.11 MiB (2.09s)` · `Y200_s800`: `43.02/6.57 MiB (1.97s)` |

## 5. Explicit Per-50y `AC-OG-30` Auto-Pause Windows (`0 / 4 / 16` Watched Cast)

| Run | `0`-watched (mean / windows) | `4`-watched (mean / windows) | `16`-watched (mean / windows / refills) |
|---|---|---|---|
| `cycle10-standard-seed11-200y` | `4.25` (1200_1250:3, 1250_1300:5, 1300_1350:5, 1350_1400:4) | `16.00` (1200_1250:12, 1250_1300:16, 1300_1350:21, 1350_1400:14) | `24.50` (1200_1250:26, 1250_1300:25, 1300_1350:29, 1350_1400:18; refills=`43`) |
| `cycle10-standard-seed11-400y` | `4.25` (1200_1250:3, 1250_1300:5, 1300_1350:5, 1350_1400:4, 1400_1450:2, 1450_1500:4, 1500_1550:6, 1550_1600:5) | `12.63` (1200_1250:12, 1250_1300:16, 1300_1350:21, 1350_1400:14, 1400_1450:6, 1450_1500:8, 1500_1550:11, 1550_1600:13) | `21.63` (1200_1250:26, 1250_1300:25, 1300_1350:29, 1350_1400:18, 1400_1450:19, 1450_1500:18, 1500_1550:20, 1550_1600:17; refills=`60`) |
| `cycle10-standard-seed23-200y` | `5.00` (1200_1250:3, 1250_1300:4, 1300_1350:6, 1350_1400:7) | `16.00` (1200_1250:16, 1250_1300:15, 1300_1350:14, 1350_1400:19) | `28.75` (1200_1250:27, 1250_1300:32, 1300_1350:31, 1350_1400:25; refills=`59`) |
| `cycle10-standard-seed37-200y` | `3.50` (1200_1250:3, 1250_1300:4, 1300_1350:3, 1350_1400:3) | `13.50` (1200_1250:15, 1250_1300:13, 1300_1350:10, 1350_1400:15) | `24.75` (1200_1250:23, 1250_1300:26, 1300_1350:29, 1350_1400:20; refills=`43`) |
| `cycle10-standard-seed41-200y` | `4.75` (1200_1250:4, 1250_1300:6, 1300_1350:5, 1350_1400:4) | `13.75` (1200_1250:12, 1250_1300:14, 1300_1350:18, 1350_1400:11) | `24.25` (1200_1250:22, 1250_1300:26, 1300_1350:31, 1350_1400:17; refills=`47`) |
| `cycle10-standard-seed53-200y` | `4.50` (1200_1250:4, 1250_1300:5, 1300_1350:4, 1350_1400:5) | `14.25` (1200_1250:10, 1250_1300:17, 1300_1350:15, 1350_1400:15) | `26.50` (1200_1250:20, 1250_1300:34, 1300_1350:26, 1350_1400:26; refills=`54`) |
| `cycle10-standard-seed71-200y` | `4.00` (1200_1250:4, 1250_1300:5, 1300_1350:3, 1350_1400:3) | `13.25` (1200_1250:12, 1250_1300:12, 1300_1350:17, 1350_1400:11) | `24.00` (1200_1250:17, 1250_1300:25, 1300_1350:30, 1350_1400:23; refills=`37`) |
| `cycle10-mortal-seed11-200y` | `5.50` (1200_1250:3, 1250_1300:6, 1300_1350:6, 1350_1400:7) | `17.00` (1200_1250:12, 1250_1300:17, 1300_1350:23, 1350_1400:16) | `26.75` (1200_1250:26, 1250_1300:29, 1300_1350:30, 1350_1400:22; refills=`44`) |
| `cycle10-peaceful_dao-seed11-200y` | `2.75` (1200_1250:2, 1250_1300:1, 1300_1350:5, 1350_1400:3) | `12.00` (1200_1250:10, 1250_1300:10, 1300_1350:17, 1350_1400:11) | `23.25` (1200_1250:23, 1250_1300:18, 1300_1350:29, 1350_1400:23; refills=`42`) |
| `cycle10-turbulent_jianghu-seed11-200y` | `5.50` (1200_1250:2, 1250_1300:6, 1300_1350:8, 1350_1400:6) | `14.50` (1200_1250:9, 1250_1300:17, 1300_1350:17, 1350_1400:15) | `24.50` (1200_1250:19, 1250_1300:30, 1300_1350:25, 1350_1400:24; refills=`34`) |
| `cycle10-cataclysmic_chaos-seed11-200y` | `6.25` (1200_1250:5, 1250_1300:8, 1300_1350:7, 1350_1400:5) | `16.00` (1200_1250:14, 1250_1300:20, 1300_1350:19, 1350_1400:11) | `31.00` (1200_1250:40, 1250_1300:34, 1300_1350:27, 1350_1400:23; refills=`63`) |
| `cycle10-peaceful_dao-seed23-200y` | `2.25` (1200_1250:2, 1250_1300:2, 1300_1350:3, 1350_1400:2) | `10.25` (1200_1250:9, 1250_1300:7, 1300_1350:13, 1350_1400:12) | `21.25` (1200_1250:16, 1250_1300:22, 1300_1350:28, 1350_1400:19; refills=`35`) |
| `cycle10-turbulent_jianghu-seed23-200y` | `5.50` (1200_1250:5, 1250_1300:5, 1300_1350:6, 1350_1400:6) | `13.00` (1200_1250:12, 1250_1300:14, 1300_1350:11, 1350_1400:14) | `26.00` (1200_1250:25, 1250_1300:36, 1300_1350:23, 1350_1400:20; refills=`46`) |
| `cycle10-cataclysmic_chaos-seed23-200y` | `6.00` (1200_1250:6, 1250_1300:6, 1300_1350:6, 1350_1400:6) | `16.00` (1200_1250:17, 1250_1300:17, 1300_1350:17, 1350_1400:13) | `30.00` (1200_1250:28, 1250_1300:39, 1300_1350:28, 1350_1400:24; refills=`57`) |
| `cycle10-peaceful_dao-seed37-200y` | `2.75` (1200_1250:2, 1250_1300:3, 1300_1350:3, 1350_1400:3) | `12.25` (1200_1250:8, 1250_1300:14, 1300_1350:13, 1350_1400:14) | `25.25` (1200_1250:26, 1250_1300:24, 1300_1350:26, 1350_1400:25; refills=`50`) |
| `cycle10-turbulent_jianghu-seed37-200y` | `6.25` (1200_1250:4, 1250_1300:8, 1300_1350:5, 1350_1400:8) | `14.50` (1200_1250:14, 1250_1300:17, 1300_1350:10, 1350_1400:17) | `30.75` (1200_1250:28, 1250_1300:40, 1300_1350:26, 1350_1400:29; refills=`54`) |
| `cycle10-cataclysmic_chaos-seed37-200y` | `6.75` (1200_1250:6, 1250_1300:7, 1300_1350:7, 1350_1400:7) | `16.50` (1200_1250:13, 1250_1300:20, 1300_1350:16, 1350_1400:17) | `30.75` (1200_1250:26, 1250_1300:44, 1300_1350:23, 1350_1400:29; refills=`50`) |
| `cycle10-peaceful_dao-seed71-200y` | `2.25` (1200_1250:3, 1250_1300:2, 1300_1350:2, 1350_1400:2) | `14.00` (1200_1250:13, 1250_1300:13, 1300_1350:14, 1350_1400:16) | `24.00` (1200_1250:25, 1250_1300:20, 1300_1350:31, 1350_1400:20; refills=`41`) |
| `cycle10-turbulent_jianghu-seed71-200y` | `6.00` (1200_1250:5, 1250_1300:6, 1300_1350:8, 1350_1400:5) | `16.00` (1200_1250:19, 1250_1300:18, 1300_1350:16, 1350_1400:11) | `28.25` (1200_1250:31, 1250_1300:35, 1300_1350:24, 1350_1400:23; refills=`51`) |
| `cycle10-cataclysmic_chaos-seed71-200y` | `5.50` (1200_1250:5, 1250_1300:6, 1300_1350:6, 1350_1400:5) | `15.50` (1200_1250:19, 1250_1300:19, 1300_1350:12, 1350_1400:12) | `29.50` (1200_1250:34, 1250_1300:39, 1300_1350:23, 1350_1400:22; refills=`64`) |

## 6. 4-Seed Preset Authority Matrix (`Kendall τ`, `16/16` Series)

| Seed | Metric | `[peaceful_dao, standard, turbulent_jianghu, cataclysmic_chaos]` | `τ` |
|---:|---|---|---:|
| `11` | `wars` | `[0, 26, 142, 219]` | **`1.000`** |
| `11` | `shatters` | `[0, 5, 16, 28]` | **`1.000`** |
| `11` | `schisms` | `[4, 7, 16, 23]` | **`1.000`** |
| `11` | `ruins` | `[3, 27, 85, 117]` | **`1.000`** |
| `23` | `wars` | `[0, 67, 165, 199]` | **`1.000`** |
| `23` | `shatters` | `[0, 10, 18, 25]` | **`1.000`** |
| `23` | `schisms` | `[4, 9, 17, 22]` | **`1.000`** |
| `23` | `ruins` | `[3, 43, 86, 68]` | **`0.667`** |
| `37` | `wars` | `[1, 66, 143, 194]` | **`1.000`** |
| `37` | `shatters` | `[0, 8, 17, 27]` | **`1.000`** |
| `37` | `schisms` | `[4, 8, 16, 22]` | **`1.000`** |
| `37` | `ruins` | `[3, 48, 76, 102]` | **`1.000`** |
| `71` | `wars` | `[0, 43, 155, 203]` | **`1.000`** |
| `71` | `shatters` | `[0, 6, 21, 28]` | **`1.000`** |
| `71` | `schisms` | `[4, 6, 16, 21]` | **`1.000`** |
| `71` | `ruins` | `[3, 29, 66, 109]` | **`1.000`** |

## 7. Capture Diagnostics (`count_occluded_sect_labels`, `count_occluded_cluster_badges`, EN VI-Leaks, RGB Parity)

- `P4_QA_INFO [p4-17] occluded_cluster_badges=0`
- `P4_QA_INFO [p4-01] occluded_sect_labels=0`
- `P4_QA_INFO [p4-03] occluded_cluster_badges=0`
- `P4_QA_INFO [p4-09] occluded_sect_labels=0`
- `P4_QA_INFO [p4-12b] occluded_sect_labels=0`
- `P4_QA_INFO [p4-04] occluded_cluster_badges=0`
- `P4_QA_INFO [p4-13] occluded_cluster_badges=0`
- `P4_QA_INFO [p4-13] occluded_sect_labels=0`
- `P3_QA_INFO [p3-01] vi_realm_lineage_leaks=0`
- `P3_QA_INFO [p3-05] vi_realm_lineage_leaks=0`
- `P3_QA_INFO [p3-06] vi_realm_lineage_leaks=0`
- `P3_QA_INFO [p3-08] vi_realm_lineage_leaks=0`
- `P3_QA_INFO [p3-09] vi_realm_lineage_leaks=0`
- `P3_QA_SECT_RGB [p3-01-seed23] s1_9={"s1":"#C41E2A","s2":"#223FA8","s3":"#E0D418","s4":"#7E26AD","s5":"#0A7A72","s6":"#DE6810","s7":"#88B016","s8":"#7C7A72","s9":"#12B0CC"} all_count=50`
- `P4_QA_SECT_RGB [p4-01-seed11] s1_9={"s1":"#C41E2A","s2":"#223FA8","s3":"#E0D418","s4":"#7E26AD","s5":"#0A7A72","s6":"#DE6810","s7":"#88B016","s8":"#7C7A72","s9":"#12B0CC"} all_count=48`

## 8. Release Export & Smoke Details

- **Export (`cycle10-export-verify.json`):** `ok=True`, `failure_count=0`, `stock_exit=1`, `export_wall_s=53.78`, `files=17905`, `total=2.64 GiB (2701.96 MiB, 2,833,208,225 B)`
- **Release Smoke (`cycle10-release-smoke.json`):** `smoke_wall_s=117.94`, `stderr_bytes=0`, `worldgen_s=6.46`
  - Early `ratings=on`: `4.3 s/s`, `tick={'max': 232.564, 'mean': 161.486, 'min': 132.492, 'n': 40, 'p5': 134.39600000000002, 'p50': 160.583, 'p95': 201.16400000000002, 'p99': 232.564}`, `wall={'max': 397.85, 'mean': 232.526, 'min': 150.316, 'n': 40, 'p5': 151.443, 'p50': 195.542, 'p95': 392.987, 'p99': 397.85}`
  - Early `ratings=off`: `5.58 s/s`, `tick={'max': 244.163, 'mean': 175.848, 'min': 130.997, 'n': 40, 'p5': 141.468, 'p50': 175.059, 'p95': 239.219, 'p99': 244.163}`, `wall={'max': 246.702, 'mean': 179.341, 'min': 134.03, 'n': 40, 'p5': 145.361, 'p50': 178.487, 'p95': 243.512, 'p99': 246.702}`
  - `AC-OG-25`: `{"contender_entered_season": 6, "contender_entered_strides": 2, "contender_pid": "p57", "observer_40s_wall_s": 9.411, "observer_seasons_per_s": 4.26, "pass_contender_le_2_strides": true, "pass_overlap_ge_42": true, "pass_throughput_ge_4_5": false, "reference_40s_wall_s": 38.384, "reference_seasons_per_s": 1.04, "top50_overlap": 48, "top50_size": 50}`
  - `Y1400 load`: `mean=1.455s`, `trials=[1.417, 1.44, 1.5070000000000001]`, `ok=True`
  - Late `Y1380` `ratings=on`: `3.34 s/s`, `tick_p99=402.4 ms`, `wall={'max': 626.091, 'mean': 299.494, 'min': 150.874, 'n': 40, 'p5': 178.107, 'p50': 224.548, 'p95': 596.09, 'p99': 626.091}`
  - RSS: `Y1201=1368.2 MB` -> `Y1400=2808.7 MB`

## 9. Direct Visual Inspection Findings (15 Key Fresh Vulkan Forward+ PNGs)

- **`p3-03` (`720p` EN Drop Relic Lure):** `Tier 2 · Earth-grade (Địa)` cleanly formatted, zero `))`.
- **`p3-06` (`1080p` EN Incarnate):** `Hàn Tử Ngưu · Deity Transformation · Mid` — zero VI leaks.
- **`p3-07` (`720p` VI Ripples):** `Tìm chiếu chỉ, dư chấn…` fits cleanly at 720p; `— Triều Chung —` (zero `))`).
- **`p3-08` (`1080p` EN Create Cultivator):** `Realm: Qi Refining` — **Cycle 9 `Luyện Khí` leak FIXED**.
- **`p3-09` (`1080p` EN Bless Bloodline):** `Đàm Tùng Lại Inheritance` — standardized EN suffix, zero `Nhất Mạch` leak.
- **`p4-07` (`1080p` EN World Ledger Charts):** Dedicated `16 px` era header strip strictly above plot area (`Great Compact`, `Waning Qi`, `Golden Trade`, `Warring Sects`, `Asce…`) — **Cycle 9 overlap FIXED**.
- **`p4-08` (`1080p` VI Biography v2):** Clean 2-beat memories and 3-gen `LineageTreeCanvas` with zero overlap.
- **`p4-11` & `p4-11b` (`1080p` EN God Mode Rollback):** `> Shatter Sect` sits 100% unclipped above scroll fold even with active warning banner (`p4-11`); post-rollback stale warning banner **100% CLEARED** and button disabled (`p4-11b`).
- **`p4-15` & `p4-15b` (`1080p` EN Colour-Blind Lenses):** Crisp separation on `Titans & Relics` (`#B8142A` DT / `#642CA9` NS / `#F2D600` Relic / `#56B4E9` Lure) and `Sect Realms` (`Tùng Đào Cung` amber-gold vs `Băng Tâm Các` deep espresso-brown).
- **`p4-01`, `p4-09`, `p4-12b`, `p4-13`:** Sect-name labels draw cleanly ABOVE lower place/city/pavilion icons (`count_occluded_sect_labels() == 0`), `+N` cluster pills unoccluded (`count_occluded_cluster_badges() == 0`), and `4/4` Spotlight cards unobstructed (`p4-12b`). **Minor visual note:** upper-layer circular bronze pin discs (`⚔`/`⚑`) overlap a few letters of sect labels on `p4-01`, `p4-09`, `p4-12b`, `p4-15b` (intentional pin-layer priority, not counted by `count_occluded_sect_labels()`).

## 10. Honest Residual `CONCERNS` (Why Overall Verdict Is `CONCERNS`, Not `PASS`)

1. **`crawl_ui.gd` new `vi_token_in_en` rule caught `1,322` real VI realm tokens on EN screens** (e.g. `Luyện Khí Sơ kỳ 0%` on HUD/Z1, `Toward Trúc Cơ: Trúc Cơ Đan` in Z5 tooltip, `TextPanel:people` RealmChips). `layout=0, runtime=0, orphan=0` across all `1,105` screens.
2. **`AC-NA-19` (`0/20` runs at `p50 >= 6.0`):** all 20 runs landed at `p50 = 5.0` (`mean = 4.41–4.98`) vs `>= 6.0` target (`milestone_cadence_scale = 0.066` post-`#151` nudge; `@c10-cast` `100y` runs at `0.052` had measured `6.0`).
3. **Save/Reload bit-identity:** massive jump from Cycle 9 (`37/56 = 66.1% T/T`, `r2r=41/56`) to **`73/80 = 91.3% T/T` (`r2r = 80/80 = 100.0%!`)**, leaving `7/80` `lvr=F` splits (`400y` ×2, `mortal` ×2, `std41` ×1, `peaceful23` ×1, `turbulent23` ×1).
4. **`ht_turnover_events` (`0/6` std 200y >= 2):** standard 200y seeds hit `0–1` (`400y=2`, `cataclysmic_11=2`, `cataclysmic_37=4`, `turbulent_37=2`, `turbulent_71=2`).
5. **`AC-OG-30` per-50y `12–28` windows & `wmax <= 25y` (`17/20`):** several full 50y windows on `16`-watched spiked to `29–44` with auto-refill active (and `3/20` non-standard seeds hit `wmax = 34.75–63.75y` — `cat37, turb71, cat71`).
6. **Minor macro/prose/rel residuals:** `Kendall τ = 15/16` (`seed23` ruins `[3, 43, 86, 68]`, `τ=0.667`); `31,372` bios `ov=0, dup=3, sd=0, swd=0, swsp=0, rem=0` (`0.0096%`); `sem=15` strictly `subject_present` (`sect/fm/bcd=0` across `20/20`!); `lint=2` strictly `ruin_formed` EN/VI `core_idx` mismatch (`cat37`, `turb71`).
7. **Release smoke perf & RSS:** `AC-OG-25` `4.26 s/s` (vs `4.5`, `48/50` overlap PASS, `p57` `2/2` strides PASS), late `Y1380` `3.34 s/s` / `tick p99=402.4 ms`, multi-session RSS `2,808.7 MB` (`Y1400`, down `134 MB` vs Cycle 9's `2,942.4 MB`, still above `2.2 GiB`).
8. **Note on `git_write_tree`:** `git write-tree` hashes the staged index only (`5fd21bde97ff`); `git_diff_sha256` (`DBCF6580...`) records the full working-tree diff hash honestly.
