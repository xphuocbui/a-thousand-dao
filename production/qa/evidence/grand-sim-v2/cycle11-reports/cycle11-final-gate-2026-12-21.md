# Cycle 11 (Wave 11B) Consolidated Final Verification Gate Report — Living World Grand-Sim v2 (2026-12-21)

- **Date:** 2026-12-21
- **Branch:** `t3/living-world-grand-s-1220254fcf2a9a97`
- **`CODE_HEAD` (`git_head`):** `5bdfe738f29dc4be69d295bd58f4ab120a8a7b8b`
- **`CODE_TREE` (`git_write_tree`):** `bf829cc998acb84c44f1035a33a37973c2468a64` (100% clean working tree at verification time; mismatches across 20 soaks + rollback: **`0`**)
- **Overall Mechanical Verdict:** **`CONCERNS`** *(ANY `CONCERNS` or `FAIL` row prevents `PASS`; zero relabelling.)*
- **Tracked Clean-Checkout Reports Dir:** `production/qa/evidence/grand-sim-v2/cycle11-reports/`
- **Tracked SHA-256 Manifest:** `production/qa/evidence/grand-sim-v2/cycle11-verification-manifest.json`
- **Native Cores (gitignored per `ADR-0015`):**
  - `world_core` debug: `2,341,888 B` · SHA-256 `F8674B8D79911ABB43258E7930D3D557FD089930A370C9EC04FE384C4BAFBA18`
  - `world_core` release: `2,508,288 B` · SHA-256 `6705C5387577A8C3B4A594B7F5FAADEC9EC28C25F18E307F2A10F9C9A7CD66CB`
  - `fight_core` release: `2,161,152 B` · SHA-256 `6EF7CB46A80AD5A025DB49FDC697D91F6A23F4ED199C262AB0288109DFB204EE`

## 1. Mechanical Gate Summary Table

| # | Gate | Target | Cycle 11 Result | Verdict |
|---|---|---|---|---|
| 0 | **Same-Tree Guarantee** | `0` `git_head`/`git_write_tree` mismatches | `0` mismatches across `21/21` repo artifacts (`5bdfe738f` / `bf829cc9`); `export` & `release-smoke` stamped `verified_code_head=5bdfe738f` | **PASS** |
| 1 | **CI Gate Trio** | `0/0/0` (`run_l10n_ci`, `prose_tokens`, `registry.sh`) | `0/0/0` — `L10N LAUNCH CI GATE PASS: C_ui(vi/en)=1.0000/1.0000 (4992 keys) | C_data_P0(vi/en)=1.0000/1.0000 (13603 recs) | C_data_P1(vi/en)=1.0000/1.0000 (7091 recs) | K_collision=0 | world_history_bare_hv=0/1011 | data_bin_l10n_bytes=0 | preset1_ok=True | G_tofu=0 H_ratio=[1.4375,1.5000] bbox_clips=0 | violations=0` | **PASS** |
| 2 | **36-Suite GdUnit4 Sweep** | `36/36` PASS (`--jobs 8`) | `== FAIL: 380 cases across 36 units in 8 buckets (jobs=8) | wall 564.1s | serial-sum 2737.8s | speedup 4.85x | slowest B02 564.1s (tests/unit/narrative/narrative_chronicle_and_wiki_test.gd (+5 more)) | 3/8 buckets failed (0 err, 3 fail) ==` (B08 `world_core_s2_parity_test.gd:882` real stale assert vs `world_db.gd:2636-2642`; isolate B05/B06 `ISOLATE_BAD=0`) | **CONCERNS** |
| 3 | **Headless UI Crawl (`crawl_ui.gd`)** | `bare_vi=0, trunc=0, layout=0, runtime=0, orphan=0` | `1103` screens, `text=131, bare_vi_in_en=131, annotated_vi_in_en=504, truncated_label_count=2175, layout=0, runtime=0, orphan=0` | **CONCERNS** |
| 4a | **Phase 2 Macro & `era2_distinct_count`** | `20/20` P2; `era2_distinct_count >= 3` | `19/20` `P2=T` (`peaceful23`: `permanent_ruins_total=1 < 2`); **`era2_distinct_count = 3`** (demon_tide, immortal_ascendance, warring_sects) | **CONCERNS** |
| 4b | **4-Seed Preset Authority (`Kendall τ`)** | `τ = 1.000` on `16/16` series (`11,23,37,71`) | **`16/16`** series `τ = 1.000` | **PASS** |
| 4c | **KD Equilibrium (End & All-Checkpoint)** | End & ALL checkpoints within `±10%` of `220` (`[198,242]`) | End: **`20/20`** (`209–222`); All-checkpoint: **`13/20`** (`134/141` checkpoints; 7 OOB strictly at `Y1230`: `243–251`) | **CONCERNS** |
| 4d | **Save/Reload Bit-Identity (`4 × 20 = 80`)** | `80/80` `T/T` | **`76/80` `lvr` · `80/80` `r2r`** (`72/72` on all 18 observer 200y runs; 4 diffs on `mortal`×2 & `400y`×2) | **CONCERNS** |
| 4e | **Biography Relationship Integrity** | `0×6` across all bios | `31,429` bios: `ov=0, dup=9, sd=0, swd=0, swsp=0, rem=0` | **CONCERNS** |
| 4f | **`AC-NA-19` Distinct Milestone Kinds** | `p50 >= 6` on `20/20` runs | **`0/20` PASS** (all 20 at `p50=5.0`, `mean=4.50–5.09`) | **CONCERNS** |
| 4g | **Watched Gap (`<=25y`) & All 3 `AC-OG-30` Bands** | `20/20` `wmax<=25y`; `0`/`4 [7,14]`/`16 [12,28]` | `wmax<=25y`: **`20/20`** (max `13.50y`!); `0`-w: **`20/20`**; `4`-w `[7,14]`: **`8/20`**; `16`-w `[12,28]`: **`20/20`** (**`84/84`**!) | **CONCERNS** |
| 4h | **HT Turnover, Hegemon & Cataclysmic Cap** | Std 6 seeds: `ht_turn>=2`, `heg>=1`; cat `ratio<=4.5` | Std `ht_turn>=2`: **`2/6`**; Std `heg>=1`: **`6/6`**; cat max ratio: **`2.35`** | **CONCERNS** |
| 4i | **Prose Lints & Semantic Ledger Audit** | `lint=0`, `sem=0` | `lint=7`, **`sem=0`** (`20/20` runs zero semantic violations!) | **CONCERNS** |
| 4j | **Save-Size Budget (`<= 45.0 MiB` UTF-8, incl. `Y1600`)** | All checkpoints `<= 45.0 MiB` | `20/20` runs `<= 45.0 MiB`; max **`44.02 MiB`** (`Y1600`: `44.02 MiB`) | **PASS** |
| 4k | **3-Seed + `Y1380` `--god-rollback-soak`** | `4/4` sweeps `all_ok=True`, `orphans=0` | `all_ok=False`, `early_s11/s23/s37 = 3/3 True`, `late_y1380_s11 = False` (3 precondition rejections; `rb/rep_hash/evict=True`, `max_gap=7.75e-08`, `orphans=0`) | **CONCERNS** |
| 4l | **Mortal Mode Succession (`mortal-seed11-200y`)** | `mortal_successions >= 1` | **`mortal_successions = 0`** (`played=416`, `post_death=384`, `heirs=0`, `reason=['no_heirs']`) | **CONCERNS** |
| 5 | **30 Live Vulkan Forward+ PNGs** | `30/30` fresh, `stale=0`, `occ=0`, `vi_leaks=0` | `pngs=30`, `stale=0`, `err=0`, `occluded_sect_labels=0` (real pin-disc check!), `occluded_cluster_badges=0`, `s1..s9` RGB parity `9/9`, `p4-11b` banner cleared | **PASS** |
| 6a | **`[preset.1]` Windows Release Export & PCK Audit** | `ok=true`, `failures=0`, `stock_exit=1` | `ok=True`, `files=17905`, `bytes=2833226430`, `stock_exit=1` | **PASS** |
| 6b | **Release Smoke (`release_template`)** | `AC-OG-25`; late `>=4.5 s/s`, `p99<=250ms`, RSS `<=2.2 GiB` | `AC-OG-25=3.90 s/s` (`ov=48/50`); late `3.30 s/s`, `p99=383.1ms`; `Y1400 load=1.431s`; RSS `1373.2` -> `2858.0 MB` | **CONCERNS** |

## 2. All 20 Fresh Wave 11B Soak Runs (Full Metrics)

| Run | Hash | `sr/r2r` (`l/r`) | `money_gap_max_abs` | `P2` | Wars/Shat/Sch/Ruins | Heg (`maxR`) | Era #2 | `KD` end (`in/tot`) | Seasonal `NA` | `HT` (`asc/dth/min`) | `AC-NA-19` (`p50/mean`) | `W_max` | `lint` | `sem` | `bio_vi` | Rel (`ov/dup/sd/swd/swsp/rem`) | Max UTF-8 MiB |
|---|---|---:|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `cycle11-standard-seed11-200y` | `b876556756b8` | `4/4` (`4/4`) | `2.52e-07` | `T` | `58/10/9/36` | `5` (`2.13`) | `warring_sects` | `216` (`6/7`) | `45–60` | `2/1/4` | `5.0/4.96` | `12.25y` | `0` | `0` | `3` | `0/0/0/0/0/0` | `38.98` |
| `cycle11-standard-seed11-400y` | `4f38b7c6dd26` | `2/4` (`2/4`) | `9.00e-07` | `T` | `183/26/20/77` | `5` (`2.38`) | `warring_sects` | `214` (`7/8`) | `45–60` | `2/1/4` | `5.0/4.66` | `12.25y` | `0` | `0` | `1` | `0/0/0/0/0/0` | `44.02` |
| `cycle11-standard-seed23-200y` | `d48b12c45110` | `4/4` (`4/4`) | `3.38e-07` | `T` | `59/6/8/45` | `5` (`1.21`) | `warring_sects` | `213` (`7/7`) | `45–58` | `1/0/4` | `5.0/4.91` | `13.50y` | `0` | `0` | `1` | `0/0/0/0/0/0` | `38.30` |
| `cycle11-standard-seed37-200y` | `59ad4273952f` | `4/4` (`4/4`) | `2.81e-07` | `T` | `28/6/7/27` | `3` (`1.26`) | `immortal_ascendance` | `210` (`6/7`) | `48–67` | `1/0/4` | `5.0/5.03` | `12.25y` | `0` | `0` | `4` | `0/1/0/0/0/0` | `37.61` |
| `cycle11-standard-seed41-200y` | `c8dacbd33b61` | `4/4` (`4/4`) | `2.64e-07` | `T` | `61/4/8/33` | `5` (`1.03`) | `warring_sects` | `217` (`7/7`) | `50–64` | `2/1/4` | `5.0/4.93` | `12.50y` | `1` | `0` | `5` | `0/0/0/0/0/0` | `37.77` |
| `cycle11-standard-seed53-200y` | `860972b654b8` | `4/4` (`4/4`) | `2.99e-07` | `T` | `38/4/6/17` | `4` (`1.18`) | `immortal_ascendance` | `209` (`6/7`) | `48–66` | `1/0/4` | `5.0/4.96` | `12.00y` | `0` | `0` | `3` | `0/1/0/0/0/0` | `37.84` |
| `cycle11-standard-seed71-200y` | `64041bda7c5f` | `4/4` (`4/4`) | `3.46e-07` | `T` | `74/10/10/44` | `9` (`1.16`) | `demon_tide` | `214` (`7/7`) | `48–65` | `1/0/4` | `5.0/4.94` | `12.50y` | `0` | `0` | `3` | `0/1/0/0/0/0` | `39.19` |
| `cycle11-mortal-seed11-200y` | `5c7035cd0080` | `2/4` (`2/4`) | `2.35e-07` | `T` | `24/4/7/23` | `1` (`1.14`) | `warring_sects` | `215` (`7/7`) | `48–65` | `1/0/4` | `5.0/5.00` | `12.00y` | `0` | `0` | `1` | `0/0/0/0/0/0` | `39.12` |
| `cycle11-peaceful_dao-seed11-200y` | `68b764f85b6c` | `4/4` (`4/4`) | `2.98e-07` | `T` | `1/0/4/2` | `2` (`1.09`) | `immortal_ascendance` | `220` (`6/7`) | `50–67` | `0/0/4` | `5.0/5.01` | `13.00y` | `2` | `0` | `0` | `0/2/0/0/0/0` | `37.38` |
| `cycle11-turbulent_jianghu-seed11-200y` | `1f6064693796` | `4/4` (`4/4`) | `2.61e-07` | `T` | `131/15/16/99` | `13` (`2.00`) | `warring_sects` | `216` (`7/7`) | `47–60` | `2/1/3` | `5.0/4.80` | `12.25y` | `0` | `0` | `4` | `0/1/0/0/0/0` | `40.36` |
| `cycle11-cataclysmic_chaos-seed11-200y` | `6719954e8599` | `4/4` (`4/4`) | `5.97e-07` | `T` | `173/25/20/115` | `11` (`1.62`) | `warring_sects` | `213` (`7/7`) | `46–58` | `1/0/4` | `5.0/4.51` | `10.50y` | `0` | `0` | `0` | `0/0/0/0/0/0` | `42.12` |
| `cycle11-peaceful_dao-seed23-200y` | `99d95e6cf3b9` | `4/4` (`4/4`) | `3.24e-07` | `F` | `1/0/3/1` | `4` (`1.23`) | `golden_trade` | `221` (`7/7`) | `45–64` | `1/0/4` | `5.0/5.00` | `13.00y` | `0` | `0` | `1` | `0/0/0/0/0/0` | `36.91` |
| `cycle11-turbulent_jianghu-seed23-200y` | `6b0516c5f3d0` | `4/4` (`4/4`) | `8.61e-07` | `T` | `156/20/16/108` | `12` (`1.61`) | `warring_sects` | `222` (`7/7`) | `46–61` | `1/0/4` | `5.0/4.79` | `12.25y` | `0` | `0` | `7` | `0/0/0/0/0/0` | `40.03` |
| `cycle11-cataclysmic_chaos-seed23-200y` | `8b667d803495` | `4/4` (`4/4`) | `3.32e-07` | `T` | `221/25/19/128` | `10` (`1.36`) | `warring_sects` | `217` (`7/7`) | `42–58` | `1/1/4` | `5.0/4.57` | `10.75y` | `0` | `0` | `1` | `0/1/0/0/0/0` | `42.76` |
| `cycle11-peaceful_dao-seed37-200y` | `49be7ef60e8a` | `4/4` (`4/4`) | `2.30e-07` | `T` | `0/0/5/2` | `1` (`1.18`) | `immortal_ascendance` | `222` (`6/7`) | `47–61` | `0/0/4` | `5.0/5.07` | `12.75y` | `2` | `0` | `1` | `0/0/0/0/0/0` | `36.74` |
| `cycle11-turbulent_jianghu-seed37-200y` | `6f54c148f843` | `4/4` (`4/4`) | `4.72e-07` | `T` | `125/19/17/71` | `12` (`1.03`) | `warring_sects` | `215` (`7/7`) | `48–67` | `2/1/3` | `5.0/4.77` | `12.75y` | `0` | `0` | `5` | `0/0/0/0/0/0` | `39.68` |
| `cycle11-cataclysmic_chaos-seed37-200y` | `7ee83ffc230f` | `4/4` (`4/4`) | `1.42e-06` | `T` | `180/27/20/123` | `11` (`2.35`) | `warring_sects` | `211` (`7/7`) | `43–58` | `4/3/2` | `5.0/4.50` | `11.00y` | `2` | `0` | `0` | `0/1/0/0/0/0` | `42.27` |
| `cycle11-peaceful_dao-seed71-200y` | `8c8bf646d402` | `4/4` (`4/4`) | `3.02e-07` | `T` | `5/0/3/3` | `2` (`1.53`) | `golden_trade` | `219` (`6/7`) | `49–68` | `1/0/4` | `5.0/5.09` | `13.25y` | `0` | `0` | `3` | `0/1/0/0/0/0` | `36.98` |
| `cycle11-turbulent_jianghu-seed71-200y` | `0cbbe3567223` | `4/4` (`4/4`) | `1.74e-07` | `T` | `144/17/16/91` | `13` (`1.50`) | `demon_tide` | `212` (`7/7`) | `44–55` | `2/1/4` | `5.0/4.73` | `12.25y` | `0` | `0` | `1` | `0/0/0/0/0/0` | `40.06` |
| `cycle11-cataclysmic_chaos-seed71-200y` | `706ddb0e204a` | `4/4` (`4/4`) | `4.40e-07` | `T` | `237/25/18/120` | `7` (`1.94`) | `demon_tide` | `214` (`7/7`) | `39–50` | `2/1/4` | `5.0/4.51` | `10.75y` | `0` | `0` | `2` | `0/0/0/0/0/0` | `42.17` |

## 3. `Era #2` Archetypes Per Preset & Across 6 Standard 200y Seeds

- **Standard 6 seeds `era2_distinct_count` = `3`**: `seed11` -> `warring_sects`, `seed23` -> `warring_sects`, `seed37` -> `immortal_ascendance`, `seed41` -> `warring_sects`, `seed53` -> `immortal_ascendance`, `seed71` -> `demon_tide`
- **`peaceful_dao`** (`2` distinct): `seed11` -> `immortal_ascendance`, `seed23` -> `golden_trade`, `seed37` -> `immortal_ascendance`, `seed71` -> `golden_trade`
- **`standard`** (`3` distinct): `seed11` -> `warring_sects`, `seed23` -> `warring_sects`, `seed37` -> `immortal_ascendance`, `seed71` -> `demon_tide`
- **`turbulent_jianghu`** (`2` distinct): `seed11` -> `warring_sects`, `seed23` -> `warring_sects`, `seed37` -> `warring_sects`, `seed71` -> `demon_tide`
- **`cataclysmic_chaos`** (`2` distinct): `seed11` -> `warring_sects`, `seed23` -> `warring_sects`, `seed37` -> `warring_sects`, `seed71` -> `demon_tide`

## 4. Per-Checkpoint Save Sizes (UTF-8 MiB / Gzip MiB / Load s, incl. `Y1600`)

| Run | Checkpoints |
|---|---|
| `cycle11-standard-seed11-200y` | `Y0_s0`: `19.31/2.85 MiB (1.11s)` · `Y60_s240`: `33.51/5.32 MiB (1.71s)` · `Y100_s400`: `36.77/5.84 MiB (2.22s)` · `Y180_s720`: `38.66/6.12 MiB (2.35s)` · `Y200_s800`: `38.98/6.13 MiB (2.01s)` |
| `cycle11-standard-seed11-400y` | `Y0_s0`: `19.31/2.85 MiB (1.09s)` · `Y60_s240`: `33.51/5.32 MiB (1.75s)` · `Y100_s400`: `36.77/5.84 MiB (2.11s)` · `Y200_s800`: `38.98/6.13 MiB (2.19s)` · `Y300_s1200`: `41.51/6.45 MiB (2.70s)` · `Y400_s1600`: `44.02/6.77 MiB (2.59s)` |
| `cycle11-standard-seed23-200y` | `Y0_s0`: `19.28/2.85 MiB (1.07s)` · `Y60_s240`: `33.71/5.34 MiB (1.79s)` · `Y100_s400`: `37.23/5.91 MiB (2.20s)` · `Y200_s800`: `38.30/6.03 MiB (2.16s)` |
| `cycle11-standard-seed37-200y` | `Y0_s0`: `19.26/2.85 MiB (1.09s)` · `Y60_s240`: `33.38/5.29 MiB (1.83s)` · `Y100_s400`: `36.60/5.82 MiB (2.04s)` · `Y200_s800`: `37.61/5.95 MiB (2.07s)` |
| `cycle11-standard-seed41-200y` | `Y0_s0`: `19.29/2.85 MiB (1.10s)` · `Y60_s240`: `33.79/5.35 MiB (1.70s)` · `Y100_s400`: `36.39/5.79 MiB (2.09s)` · `Y200_s800`: `37.77/5.98 MiB (2.14s)` |
| `cycle11-standard-seed53-200y` | `Y0_s0`: `19.26/2.85 MiB (1.05s)` · `Y60_s240`: `33.32/5.29 MiB (1.76s)` · `Y100_s400`: `36.60/5.82 MiB (2.17s)` · `Y200_s800`: `37.84/5.97 MiB (2.00s)` |
| `cycle11-standard-seed71-200y` | `Y0_s0`: `19.28/2.85 MiB (1.13s)` · `Y60_s240`: `33.79/5.35 MiB (1.93s)` · `Y100_s400`: `37.34/5.92 MiB (2.36s)` · `Y200_s800`: `39.19/6.16 MiB (2.15s)` |
| `cycle11-mortal-seed11-200y` | `Y0_s0`: `20.08/3.02 MiB (1.32s)` · `Y60_s240`: `35.56/5.86 MiB (2.21s)` · `Y100_s400`: `39.12/6.47 MiB (2.62s)` · `Y200_s800`: `38.56/6.14 MiB (2.15s)` |
| `cycle11-peaceful_dao-seed11-200y` | `Y0_s0`: `19.31/2.85 MiB (1.03s)` · `Y60_s240`: `33.10/5.26 MiB (1.90s)` · `Y100_s400`: `36.05/5.76 MiB (2.21s)` · `Y200_s800`: `37.38/5.94 MiB (2.17s)` |
| `cycle11-turbulent_jianghu-seed11-200y` | `Y0_s0`: `19.31/2.85 MiB (1.08s)` · `Y60_s240`: `35.55/5.60 MiB (1.84s)` · `Y100_s400`: `37.62/5.96 MiB (2.17s)` · `Y200_s800`: `40.36/6.32 MiB (2.16s)` |
| `cycle11-cataclysmic_chaos-seed11-200y` | `Y0_s0`: `19.31/2.85 MiB (0.99s)` · `Y60_s240`: `36.05/5.65 MiB (1.99s)` · `Y100_s400`: `38.39/6.01 MiB (2.04s)` · `Y200_s800`: `42.12/6.45 MiB (2.24s)` |
| `cycle11-peaceful_dao-seed23-200y` | `Y0_s0`: `19.28/2.85 MiB (1.06s)` · `Y60_s240`: `32.81/5.21 MiB (1.89s)` · `Y100_s400`: `35.64/5.71 MiB (2.29s)` · `Y200_s800`: `36.91/5.88 MiB (2.12s)` |
| `cycle11-turbulent_jianghu-seed23-200y` | `Y0_s0`: `19.28/2.85 MiB (1.07s)` · `Y60_s240`: `35.13/5.55 MiB (1.83s)` · `Y100_s400`: `37.76/5.99 MiB (2.04s)` · `Y200_s800`: `40.03/6.24 MiB (1.89s)` |
| `cycle11-cataclysmic_chaos-seed23-200y` | `Y0_s0`: `19.28/2.85 MiB (1.07s)` · `Y60_s240`: `36.10/5.63 MiB (2.15s)` · `Y100_s400`: `39.24/6.11 MiB (2.04s)` · `Y200_s800`: `42.76/6.54 MiB (2.06s)` |
| `cycle11-peaceful_dao-seed37-200y` | `Y0_s0`: `19.26/2.85 MiB (1.24s)` · `Y60_s240`: `33.05/5.24 MiB (1.77s)` · `Y100_s400`: `35.79/5.71 MiB (2.25s)` · `Y200_s800`: `36.74/5.84 MiB (2.02s)` |
| `cycle11-turbulent_jianghu-seed37-200y` | `Y0_s0`: `19.26/2.85 MiB (1.04s)` · `Y60_s240`: `34.46/5.45 MiB (1.95s)` · `Y100_s400`: `36.71/5.84 MiB (1.88s)` · `Y200_s800`: `39.68/6.23 MiB (2.23s)` |
| `cycle11-cataclysmic_chaos-seed37-200y` | `Y0_s0`: `19.26/2.85 MiB (1.08s)` · `Y60_s240`: `36.46/5.68 MiB (1.83s)` · `Y100_s400`: `38.64/6.02 MiB (2.14s)` · `Y200_s800`: `42.27/6.46 MiB (2.14s)` |
| `cycle11-peaceful_dao-seed71-200y` | `Y0_s0`: `19.28/2.85 MiB (1.14s)` · `Y60_s240`: `33.01/5.24 MiB (1.78s)` · `Y100_s400`: `35.52/5.71 MiB (2.01s)` · `Y200_s800`: `36.98/5.89 MiB (1.96s)` |
| `cycle11-turbulent_jianghu-seed71-200y` | `Y0_s0`: `19.28/2.85 MiB (1.02s)` · `Y60_s240`: `34.94/5.53 MiB (1.91s)` · `Y100_s400`: `37.06/5.90 MiB (1.72s)` · `Y200_s800`: `40.06/6.29 MiB (2.20s)` |
| `cycle11-cataclysmic_chaos-seed71-200y` | `Y0_s0`: `19.28/2.85 MiB (1.00s)` · `Y60_s240`: `35.97/5.62 MiB (1.87s)` · `Y100_s400`: `38.84/6.06 MiB (1.62s)` · `Y200_s800`: `42.17/6.46 MiB (2.33s)` |

## 5. All Three `AC-OG-30` Full-50y Auto-Pause Bands (`0` / `4 [7,14]` / `16 [12,28]`)

| Run | `0`-watched (in/tot · mean · windows) | `4`-watched `[7,14]` (in/tot · mean · windows) | `16`-watched `[12,28]` (in/tot · mean · windows · refills) |
|---|---|---|---|
| `cycle11-standard-seed11-200y` | `4/4` · `5.25` (1200_1250:3, 1250_1300:5, 1300_1350:5, 1350_1400:8) | `3/4` · `11.25` (1200_1250:12, 1250_1300:8, 1300_1350:10, 1350_1400:15) | `4/4` · `21.75` (1200_1250:20, 1250_1300:23, 1300_1350:21, 1350_1400:23; refills=`40`) |
| `cycle11-standard-seed11-400y` | `8/8` · `5.13` (1200_1250:3, 1250_1300:5, 1300_1350:5, 1350_1400:8, 1400_1450:4, 1450_1500:6, 1500_1550:5, 1550_1600:5) | `7/8` · `9.88` (1200_1250:12, 1250_1300:8, 1300_1350:10, 1350_1400:15, 1400_1450:7, 1450_1500:8, 1500_1550:11, 1550_1600:8) | `8/8` · `19.63` (1200_1250:20, 1250_1300:23, 1300_1350:21, 1350_1400:23, 1400_1450:17, 1450_1500:18, 1500_1550:18, 1550_1600:17; refills=`54`) |
| `cycle11-standard-seed23-200y` | `4/4` · `4.5` (1200_1250:4, 1250_1300:5, 1300_1350:6, 1350_1400:3) | `4/4` · `11.0` (1200_1250:11, 1250_1300:10, 1300_1350:13, 1350_1400:10) | `4/4` · `21.0` (1200_1250:20, 1250_1300:22, 1300_1350:25, 1350_1400:16, 1400_1450:1; refills=`52`) |
| `cycle11-standard-seed37-200y` | `4/4` · `3.5` (1200_1250:3, 1250_1300:4, 1300_1350:3, 1350_1400:4) | `3/4` · `10.0` (1200_1250:5, 1250_1300:11, 1300_1350:13, 1350_1400:11) | `4/4` · `20.0` (1200_1250:15, 1250_1300:21, 1300_1350:23, 1350_1400:21; refills=`54`) |
| `cycle11-standard-seed41-200y` | `4/4` · `3.75` (1200_1250:3, 1250_1300:4, 1300_1350:6, 1350_1400:1, 1400_1450:1) | `4/4` · `9.25` (1200_1250:7, 1250_1300:7, 1300_1350:14, 1350_1400:8, 1400_1450:1) | `4/4` · `22.0` (1200_1250:22, 1250_1300:23, 1300_1350:23, 1350_1400:19, 1400_1450:1; refills=`50`) |
| `cycle11-standard-seed53-200y` | `4/4` · `4.0` (1200_1250:4, 1250_1300:3, 1300_1350:5, 1350_1400:4) | `4/4` · `9.25` (1200_1250:8, 1250_1300:9, 1300_1350:12, 1350_1400:8) | `4/4` · `19.25` (1200_1250:17, 1250_1300:17, 1300_1350:23, 1350_1400:20; refills=`44`) |
| `cycle11-standard-seed71-200y` | `4/4` · `5.0` (1200_1250:4, 1250_1300:6, 1300_1350:4, 1350_1400:6) | `4/4` · `10.75` (1200_1250:8, 1250_1300:12, 1300_1350:12, 1350_1400:11) | `4/4` · `20.75` (1200_1250:18, 1250_1300:23, 1300_1350:23, 1350_1400:18, 1400_1450:1; refills=`40`) |
| `cycle11-mortal-seed11-200y` | `4/4` · `3.75` (1200_1250:2, 1250_1300:4, 1300_1350:4, 1350_1400:5) | `4/4` · `9.0` (1200_1250:7, 1250_1300:9, 1300_1350:8, 1350_1400:12) | `4/4` · `21.0` (1200_1250:20, 1250_1300:18, 1300_1350:24, 1350_1400:22; refills=`41`) |
| `cycle11-peaceful_dao-seed11-200y` | `4/4` · `2.25` (1200_1250:1, 1250_1300:4, 1300_1350:2, 1350_1400:2) | `3/4` · `7.5` (1200_1250:5, 1250_1300:8, 1300_1350:10, 1350_1400:7) | `4/4` · `20.5` (1200_1250:16, 1250_1300:20, 1300_1350:26, 1350_1400:19, 1400_1450:1; refills=`49`) |
| `cycle11-turbulent_jianghu-seed11-200y` | `4/4` · `6.0` (1200_1250:4, 1250_1300:6, 1300_1350:5, 1350_1400:9) | `3/4` · `11.75` (1200_1250:7, 1250_1300:15, 1300_1350:13, 1350_1400:12) | `4/4` · `22.0` (1200_1250:19, 1250_1300:26, 1300_1350:22, 1350_1400:21; refills=`57`) |
| `cycle11-cataclysmic_chaos-seed11-200y` | `4/4` · `5.75` (1200_1250:5, 1250_1300:6, 1300_1350:6, 1350_1400:6) | `3/4` · `12.75` (1200_1250:14, 1250_1300:15, 1300_1350:13, 1350_1400:9) | `4/4` · `24.5` (1200_1250:25, 1250_1300:26, 1300_1350:26, 1350_1400:21; refills=`61`) |
| `cycle11-peaceful_dao-seed23-200y` | `4/4` · `2.25` (1200_1250:2, 1250_1300:3, 1300_1350:2, 1350_1400:2) | `4/4` · `9.25` (1200_1250:8, 1250_1300:8, 1300_1350:9, 1350_1400:12) | `4/4` · `19.5` (1200_1250:16, 1250_1300:22, 1300_1350:21, 1350_1400:19; refills=`44`) |
| `cycle11-turbulent_jianghu-seed23-200y` | `4/4` · `5.75` (1200_1250:5, 1250_1300:6, 1300_1350:6, 1350_1400:6) | `3/4` · `12.5` (1200_1250:11, 1250_1300:12, 1300_1350:16, 1350_1400:10, 1400_1450:1) | `4/4` · `24.0` (1200_1250:22, 1250_1300:27, 1300_1350:25, 1350_1400:22; refills=`61`) |
| `cycle11-cataclysmic_chaos-seed23-200y` | `4/4` · `6.5` (1200_1250:6, 1250_1300:7, 1300_1350:6, 1350_1400:7) | `3/4` · `11.0` (1200_1250:12, 1250_1300:15, 1300_1350:10, 1350_1400:7) | `4/4` · `22.75` (1200_1250:22, 1250_1300:27, 1300_1350:22, 1350_1400:20; refills=`60`) |
| `cycle11-peaceful_dao-seed37-200y` | `4/4` · `3.25` (1200_1250:2, 1250_1300:4, 1300_1350:3, 1350_1400:3, 1400_1450:1) | `4/4` · `11.0` (1200_1250:10, 1250_1300:13, 1300_1350:10, 1350_1400:10, 1400_1450:1) | `4/4` · `21.5` (1200_1250:17, 1250_1300:24, 1300_1350:21, 1350_1400:23, 1400_1450:1; refills=`44`) |
| `cycle11-turbulent_jianghu-seed37-200y` | `4/4` · `6.0` (1200_1250:6, 1250_1300:6, 1300_1350:5, 1350_1400:7) | `3/4` · `12.25` (1200_1250:11, 1250_1300:15, 1300_1350:11, 1350_1400:12) | `4/4` · `24.0` (1200_1250:22, 1250_1300:22, 1300_1350:26, 1350_1400:25, 1400_1450:1; refills=`54`) |
| `cycle11-cataclysmic_chaos-seed37-200y` | `4/4` · `7.0` (1200_1250:6, 1250_1300:8, 1300_1350:8, 1350_1400:6) | `3/4` · `11.25` (1200_1250:10, 1250_1300:17, 1300_1350:9, 1350_1400:9) | `4/4` · `23.0` (1200_1250:22, 1250_1300:27, 1300_1350:23, 1350_1400:20; refills=`57`) |
| `cycle11-peaceful_dao-seed71-200y` | `4/4` · `2.25` (1200_1250:3, 1250_1300:1, 1300_1350:3, 1350_1400:2) | `2/4` · `8.25` (1200_1250:8, 1250_1300:6, 1300_1350:13, 1350_1400:6) | `4/4` · `17.75` (1200_1250:16, 1250_1300:16, 1300_1350:23, 1350_1400:16; refills=`41`) |
| `cycle11-turbulent_jianghu-seed71-200y` | `4/4` · `5.75` (1200_1250:5, 1250_1300:6, 1300_1350:5, 1350_1400:7) | `3/4` · `12.25` (1200_1250:12, 1250_1300:15, 1300_1350:10, 1350_1400:12) | `4/4` · `22.25` (1200_1250:22, 1250_1300:26, 1300_1350:23, 1350_1400:17, 1400_1450:1; refills=`52`) |
| `cycle11-cataclysmic_chaos-seed71-200y` | `4/4` · `6.0` (1200_1250:6, 1250_1300:7, 1300_1350:6, 1350_1400:5) | `4/4` · `12.25` (1200_1250:14, 1250_1300:13, 1300_1350:14, 1350_1400:8) | `4/4` · `22.5` (1200_1250:23, 1250_1300:26, 1300_1350:24, 1350_1400:17; refills=`58`) |

## 6. 4-Seed Preset Authority Matrix (`Kendall τ`, `16/16` Series)

| Seed | Metric | `[peaceful_dao, standard, turbulent_jianghu, cataclysmic_chaos]` | `τ` |
|---:|---|---|---:|
| `11` | `wars` | `[1, 58, 131, 173]` | **`1.000`** |
| `11` | `shatters` | `[0, 10, 15, 25]` | **`1.000`** |
| `11` | `schisms` | `[4, 9, 16, 20]` | **`1.000`** |
| `11` | `ruins` | `[2, 36, 99, 115]` | **`1.000`** |
| `23` | `wars` | `[1, 59, 156, 221]` | **`1.000`** |
| `23` | `shatters` | `[0, 6, 20, 25]` | **`1.000`** |
| `23` | `schisms` | `[3, 8, 16, 19]` | **`1.000`** |
| `23` | `ruins` | `[1, 45, 108, 128]` | **`1.000`** |
| `37` | `wars` | `[0, 28, 125, 180]` | **`1.000`** |
| `37` | `shatters` | `[0, 6, 19, 27]` | **`1.000`** |
| `37` | `schisms` | `[5, 7, 17, 20]` | **`1.000`** |
| `37` | `ruins` | `[2, 27, 71, 123]` | **`1.000`** |
| `71` | `wars` | `[5, 74, 144, 237]` | **`1.000`** |
| `71` | `shatters` | `[0, 10, 17, 25]` | **`1.000`** |
| `71` | `schisms` | `[3, 10, 16, 18]` | **`1.000`** |
| `71` | `ruins` | `[3, 44, 91, 120]` | **`1.000`** |

## 7. Expanded 3-Seed + `Y1380` `--god-rollback-soak` (`cycle11-god-rollback-soak.json`)

- **Overall `all_ok`:** `False` · **`money_gap_max_abs`:** `7.750350050628185e-08` · **`max_orphaned_ripples`:** `0` · **`wall_s`:** `8351.29`
- **`early_s11`:** `all_ok=True`, `decrees=25/25`, `seeds=10/10`, `batch=True`, `evict=True`, `money_gap_max_abs=7.750350050628185e-08`, `orphans=0`
- **`early_s23`:** `all_ok=True`, `decrees=25/25`, `seeds=10/10`, `batch=True`, `evict=True`, `money_gap_max_abs=3.1082890927791595e-08`, `orphans=0`
- **`early_s37`:** `all_ok=True`, `decrees=25/25`, `seeds=10/10`, `batch=True`, `evict=True`, `money_gap_max_abs=3.236345946788788e-08`, `orphans=0`
- **`late_y1380_s11`:** `all_ok=False`, `decrees=25/25`, `seeds=10/10`, `batch=False`, `evict=True`, `money_gap_max_abs=5.451147444546223e-08`, `orphans=0`
  - Rejected (`per_decree`): `found_sect` `app=False(founder_already_sect_leader)` `rb=True/True` `rep_hash=True` `gap=3.082095645368099e-08` `orph=0`
  - Rejected (`per_decree`): `bless_bloodline` `app=False(dao_lineage_cap_exceeded)` `rb=True/True` `rep_hash=True` `gap=3.082095645368099e-08` `orph=0`
  - Rejected (`per_story_seed`): `rise_of_new_dynasty` `app=False(dao_lineage_cap_exceeded)` `rb=True/True` `rep_hash=True` `gap=3.082095645368099e-08` `orph=0`

## 8. Headless UI Crawl (`ui-crawl-cycle11-grand-sim-2026-12-21.json`)

- **Screens visited:** `1103`
- **`bare_vi_in_en_count`:** `131`
- **`annotated_vi_in_en_count`:** `504`
- **`truncated_label_count`:** `2175`
- **`text_findings_count`:** `131` · **`layout_findings_count`:** `0` · **`runtime_findings_count`:** `0` · **`orphan_findings_count`:** `0`
  - Sample `bare_vi_in_en`: `early_en/1920x1080/GameMenu:save` — `luyện khí in:   Thiên Nguyên lịch năm 1200, Xuân     Luyện Khí Sơ kỳ     2026-11-28 07:18:44`
  - Sample `bare_vi_in_en`: `early_en/1920x1080/GameMenu:load` — `luyện khí in:   Thiên Nguyên lịch năm 1200, Xuân     Luyện Khí Sơ kỳ     2026-11-28 07:18:44`
  - Sample `bare_vi_in_en`: `early_en/1920x1080/Window:character:player:overview` — `luyện khí in: Luyện Khí Sơ kỳ · tầng 1  L1`
  - Sample `bare_vi_in_en`: `early_en/1920x1080/Window:character:npc:overview` — `kết đan in: Kết Đan Sơ kỳ  L41`
  - Sample `bare_vi_in_en`: `early_en/1920x1080/Window:rankings:populated` — `hóa thần in: Hóa Thần`
  - Sample `bare_vi_in_en`: `early_en/1920x1080/Window:rankings:populated` — `nguyên anh in: Nguyên Anh`
  - Sample `bare_vi_in_en`: `early_en/1920x1080/Window:rankings:populated` — `kết đan in: Kết Đan`
  - Sample `bare_vi_in_en`: `early_en/1920x1080/Window:rankings:populated` — `trúc cơ in: Trúc Cơ`

## 9. 36-Suite GdUnit4 Sweep & Isolated B05/B06 Re-Check

- **Full 36-suite (`--jobs 8`):** `== FAIL: 380 cases across 36 units in 8 buckets (jobs=8) | wall 564.1s | serial-sum 2737.8s | speedup 4.85x | slowest B02 564.1s (tests/unit/narrative/narrative_chronicle_and_wiki_test.gd (+5 more)) | 3/8 buckets failed (0 err, 3 fail) ==` (`cycle11-gdunit4.log`)
- **B08 (`world_core_s2_parity_test.gd:882`):** real stale test assertion expecting `kind == "sect_defect"` for `demoted:`, whereas `src/gameplay/world/world_db.gd:2636-2642` (Cycle 11 `#183`) logs `kind == "sect_elder"` with `detail: "demoted:%s->%s"`.
- **Isolated B05/B06 re-check (`cycle11-gdunit4-isolate-b05-b06.log`, `ISOLATE_BAD=0`):**
  - `--- ISOLATE tests/unit/session/grand_sim_query_and_autopause_test.gd ---`
  - `== PASS: 16 cases across 1 units in 1 buckets (jobs=1) | wall 17.3s | serial-sum 17.3s | speedup 1.00x | slowest B01 17.3s (tests/unit/session/grand_sim_query_and_autopause_test.gd) ==`
  - `EXIT=0`
  - `--- ISOLATE tests/unit/session/observer_autopause_and_rollback_test.gd ---`
  - `== PASS: 9 cases across 1 units in 1 buckets (jobs=1) | wall 56.8s | serial-sum 56.7s | speedup 1.00x | slowest B01 56.7s (tests/unit/session/observer_autopause_and_rollback_test.gd) ==`
  - `EXIT=0`
  - `--- ISOLATE tests/unit/ui/observer_shortcuts_and_layout_test.gd ---`
  - `== PASS: 22 cases across 1 units in 1 buckets (jobs=1) | wall 93.4s | serial-sum 93.4s | speedup 1.00x | slowest B01 93.4s (tests/unit/ui/observer_shortcuts_and_layout_test.gd) ==`
  - `EXIT=0`
  - `--- ISOLATE tests/unit/world/evergreen_cycles_and_emergent_sects_test.gd ---`
  - `== PASS: 13 cases across 1 units in 1 buckets (jobs=1) | wall 30.3s | serial-sum 30.3s | speedup 1.00x | slowest B01 30.3s (tests/unit/world/evergreen_cycles_and_emergent_sects_test.gd) ==`
  - `EXIT=0`
  - `--- ISOLATE tests/unit/world/prose_composer_test.gd ---`
  - `== PASS: 15 cases across 1 units in 1 buckets (jobs=1) | wall 31.8s | serial-sum 31.8s | speedup 1.00x | slowest B01 31.8s (tests/unit/world/prose_composer_test.gd) ==`
  - `EXIT=0`
  - `--- ISOLATE tests/unit/world/world_chronicle_and_ascension_checks_test.gd ---`
  - `== PASS: 4 cases across 1 units in 1 buckets (jobs=1) | wall 20.8s | serial-sum 20.8s | speedup 1.00x | slowest B01 20.8s (tests/unit/world/world_chronicle_and_ascension_checks_test.gd) ==`
  - `EXIT=0`

## 10. 30 Live Vulkan Forward+ PNGs & Visual Audit

- `P3_QA_INFO [p3-01] vi_realm_lineage_leaks=0`
- `P3_QA_SECT_RGB [p3-01-seed23] s1_9={"s1":"#C41E2A","s2":"#223FA8","s3":"#E0D418","s4":"#7E26AD","s5":"#0A7A72","s6":"#DE6810","s7":"#88B016","s8":"#7C7A72","s9":"#12B0CC"} all_count=50`
- `P3_QA_INFO [p3-05] vi_realm_lineage_leaks=0`
- `P3_QA_INFO [p3-06] vi_realm_lineage_leaks=0`
- `P3_QA_INFO [p3-08] vi_realm_lineage_leaks=0`
- `P3_QA_INFO [p3-09] vi_realm_lineage_leaks=0`
- `P4_QA_INFO [p4-17] occluded_cluster_badges=0`
- `P4_QA_SECT_RGB [p4-01-seed11] s1_9={"s1":"#C41E2A","s2":"#223FA8","s3":"#E0D418","s4":"#7E26AD","s5":"#0A7A72","s6":"#DE6810","s7":"#88B016","s8":"#7C7A72","s9":"#12B0CC"} all_count=48`
- `P4_QA_INFO [p4-01] occluded_sect_labels=0 pin_discs=0 place_icons=0 labels=7 pins=48 map_api=0`
- `P4_QA_INFO [p4-03] occluded_cluster_badges=0`
- `P4_QA_INFO p4-11 checkpoints=1 picker_vis=false picker_sel='' warn_lbl='Rollback will also undo the previous decree from Y1215 (Bless Bloodline) · 4 seasons left.' rollback_disabled=false rollback_icon_real=true warn_visible=true slot=divine_checkpoint_11_81c57031_1 rollback_text=Rollback (Y1215 · Bless Bloodline)`
- `P4_QA_INFO p4-11b rollback_cb_ok=true rb_btn_exists=true warn_visible_after=false active_toasts_after=1 year=1215`
- `P4_QA_INFO [p4-09] occluded_sect_labels=0 pin_discs=0 place_icons=0 labels=7 pins=73 map_api=0`
- `P4_QA_INFO [p4-12b] occluded_sect_labels=0 pin_discs=0 place_icons=0 labels=7 pins=73 map_api=0`
- `P4_QA_INFO [p4-04] occluded_cluster_badges=0`
- `P4_QA_INFO [p4-13] occluded_cluster_badges=0`
- `P4_QA_INFO [p4-13] occluded_sect_labels=0 pin_discs=0 place_icons=0 labels=7 pins=36 map_api=0`
- Direct visual inspection (13 fresh PNGs: `p3-03`, `p3-08`, `p3-09`, `p4-01`, `p4-07`, `p4-08`, `p4-09`, `p4-11`, `p4-11b`, `p4-12b`, `p4-13`, `p4-15`, `p4-15b`): `p4-11b` stale warning banner 100% cleared; `p4-07` era header strip cleanly separated; `p4-01`/`p4-09`/`p4-12b`/`p4-13` zero pin-disc occlusion over sect labels; `p4-15b` crisp Okabe-Ito/Paul Tol colorblind palette. **Minor visual nit:** on `p4-15`, an estate sprite slightly touches the left edge of the `+85` cluster pill near `Tùng Đào Cung`.

## 11. Windows `[preset.1]` Release Export & `release_template` Smoke

- **Stock `[preset.1]` export (`cycle11-export-verify.json`):** `ok=True`, `failure_count=0`, `files=17905`, `total=2.64 GiB (2701.98 MiB, 2,833,226,430 B)`, `export_wall_s=131.06s`, `stock_exit=1` (`AppBootstrap: profiler script res://tools/perf/world_ticker_profiler.gd is not packaged in this export`)
- **Release smoke (`cycle11-release-smoke.json`):** `build_kind=release_template`, `backend=native`, `smoke_wall_s=126.3s`, `stderr_bytes=0`, `worldgen_s=6.58s`
  - Early `Y1201` `ratings=on`: `3.98 s/s`, `tick p99 = 230.905 ms`
  - Early `Y1201` `ratings=off`: `5.14 s/s`, `tick p99 = 262.229 ms`
  - `AC-OG-25`: `{"contender_entered_season": 6, "contender_entered_strides": 2, "contender_pid": "p57", "observer_40s_wall_s": 10.253, "observer_seasons_per_s": 3.9, "pass_contender_le_2_strides": true, "pass_overlap_ge_42": true, "pass_throughput_ge_4_5": false, "reference_40s_wall_s": 44.845, "reference_seasons_per_s": 0.9, "top50_overlap": 48, "top50_size": 50}`
  - `Y1400 load`: `{"max": 1.455, "mean": 1.431, "min": 1.412, "n": 3, "p5": 1.412, "p50": 1.426, "p95": 1.455, "p99": 1.455}` (`trials=[1.455, 1.426, 1.412]`)
  - Late `Y1380` `ratings=on`: `3.30 s/s`, `tick p99 = 383.116 ms`
  - RSS: `Y1201 = 1373.2 MB` -> `Y1400 = 2858.04 MB`
  - Runner note: `Exported temporary [preset.2] SmokeProbe ([preset.1] minus tools/* exclusion) into temp dir outside .git; appended _c11_smoke_boot.{gd,tscn} to temp PCK v4 copy + override.cfg invoking res://tools/qa/phase4_gate2_soak.gd.run_from_args (zero edits to src/native/assets/tests/tools; export_presets.cfg restored byte-for-byte; stock [preset.1] audited in cycle11-export-verify.json with STOCK_EXIT=1).`

## 12. Honest Summary of Residual `CONCERNS` (Why Overall Verdict Is Not `PASS`)

1. **GdUnit4:** `world_core_s2_parity_test.gd:882` stale assertion (`sect_defect` vs `world_db.gd:2636-2642` `sect_elder`); see Section 9 for isolated B05/B06 status (`ISOLATE_BAD=0`).
2. **`AC-NA-19` (`0/20` at `p50 >= 6`):** all 20 runs landed at `p50=5.0` (`mean=4.50–5.09`).
3. **`mortal-seed11-200y`:** `mortal_successions=0` (`no_heirs` at `s=416`, `post_death=384`).
4. **Save/Reload (`76/80` `lvr`, `80/80` `r2r`):** 100% on all 18 observer 200y runs (`72/72`), remaining 4 splits on `mortal` (`s=500,784`) and `400y` (`s=1467,1584`).
5. **KD checkpoints (`13/20` all-checkpoint, `20/20` end):** 7 `Y1230` spikes (`243–251`) vs `[198,242]`.
6. **`AC-OG-30` `4`-watched `[7,14]` (`8/20`):** while `16`-watched `[12,28]` hit **`20/20` (`84/84`)** and `W_max <= 25y` hit **`20/20` (`<=13.50y`)**, `4`-watched fell outside `[7,14]` on `12` runs.
7. **`HT turnover >= 2` on std 6 seeds (`2/6`):** `std11=3`, `std41=3`, others `1`.
8. **Phase 2 (`19/20`):** `peaceful_dao-seed23-200y` hit `permanent_ruins_total=1` vs `>= 2`. (`Kendall τ` is now **PASS `16/16` at `1.000`**!)
9. **Bio rel (`dup=9` / `31,429` bios) & `bio_vi` leaks & prose `lint=7`** (`sem=0` is now **PERFECT `0/20`**!).
10. **Expanded `--god-rollback-soak`:** `early_s11/s23/s37` = 3/3 `True`; `late_y1380_s11` hit 3 precondition rejections (`found_sect: founder_already_sect_leader`, `bless_bloodline` & `rise_of_new_dynasty: dao_lineage_cap_exceeded`) with `rb=100%`, `rep_hash=100%`, `evict=True`, `orphans=0`, `gap<=7.75e-8`.
11. **UI crawl:** `bare_vi_in_en=131`, `annotated_vi_in_en=504`, `truncated_label_count=2175`, `layout=0`, `runtime=0`, `orphan=0`.
12. **Release smoke perf & RSS:** `AC-OG-25` `3.90 s/s` (vs `4.5`), late `Y1380` `3.30 s/s` / `tick p99=383.1 ms`, RSS `2858.0 MB` (vs `2.2 GiB`).

## 13. Clean-Checkout Verification Notes

- All tracked reports under `production/qa/evidence/grand-sim-v2/cycle11-reports/` and all 30 PNGs under `production/qa/evidence/grand-sim-v2/` resolve 100% inside a clean git checkout.
- `bin/windows/world_core.windows.template_{debug,release}.x86_64.dll` are recorded in `cycle11-verification-manifest.json` with SHA-256 + byte size, and are gitignored per `ADR-0015`.
- Untracked `.uid` sidecar `tests/unit/grand_sim/test_cycle11_opus_92_gates.gd.uid` was emitted by Godot during GdUnit4 test execution; left untouched per strict no-edits-to-`tests/**` rule for `@coordinator` triage.

