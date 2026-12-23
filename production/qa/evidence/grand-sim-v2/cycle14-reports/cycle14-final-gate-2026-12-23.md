# Cycle 14 (Wave 14B) Consolidated Final Verification Gate Report — Living World Grand-Sim v2 (2026-12-23)

- **Date:** 2026-12-23
- **Branch:** `t3/living-world-grand-sim-depth`
- **`CODE_HEAD` (`git_head`):** `e0bed68da7894e5a170c0672af9dc2581432c8e7`
- **`CODE_TREE` (`git_write_tree`):** `0875b284fac618fa673d0654fe58ba33e3b52e5f` (mismatches across `26/26` JSON artifacts: **`0`**)
- **Overall Mechanical Verdict:** **`FAIL`** *(PASS=12, CONCERNS=5, FAIL=2; ANY `CONCERNS` or `FAIL` prevents `PASS`; zero relabelling.)*
- **Tracked Clean-Checkout Reports Dir:** `production/qa/evidence/grand-sim-v2/cycle14-reports/`
- **Tracked SHA-256 Manifest:** `production/qa/evidence/grand-sim-v2/cycle14-verification-manifest.json`
- **Native Cores (gitignored per `ADR-0015`):**
  - `world_core.windows.template_debug.x86_64.dll`: `4,239,872 B` · SHA-256 `E40016A1AFE4BA48DEB393F9652B873F816B346B8D14ABFEB4D5712295EFDA5A`
  - `world_core.windows.template_release.x86_64.dll`: `4,054,528 B` · SHA-256 `C86391F8C017A8B8BCFDD38DCBDB59503DC7C0A4612CC8F101C1BA83759B55C0`
  - `fight_core.windows.template_debug.x86_64.dll`: `2,471,424 B` · SHA-256 `3C7B5AA09DB80467C540237D68224E5187C0483B36E6D5EEC42BD672F7A6CE72`
  - `fight_core.windows.template_release.x86_64.dll`: `2,217,984 B` · SHA-256 `BBCB5C89FC92033E0B5880F0E3E5B351D3C814C19026CF6B6A361E203746B681`

## 1. Mechanical Gate Summary Table

| # | Gate | Target | Cycle 14 Result | Verdict |
|---|---|---|---|---|
| 0 | **Same-Tree Guarantee** | `0` `git_head`/`git_write_tree`/`git_branch` mismatches | `0` mismatches across `26/26` JSON artifacts (`e0bed68d` / `0875b284` / `t3/living-world-grand-sim-depth`) | **PASS** |
| 1 | **`check.py` (18/18) & CI Gate Trio** | `0/0/0/0` (`check.py`, `run_l10n_ci`, `prose_tokens`, `registry.sh`) | `SUMMARY: CHECK=0 L10N=0 PROSE=0 REGISTRY=0 WALL_S=64.99` — `check: 18 passed, 0 failed, 0 skipped in 36.8 s` · `L10N LAUNCH CI GATE PASS: C_ui(vi/en)=1.0000/1.0000 (5038 keys) | C_data_P0(vi/en)=1.0000/1.0000 (13603 recs) | C_data_P1(vi/en)=1.0000/1.0000 (7091 recs) | K_collision=0 | world_history_bare_hv=0/1011 | data_bin_l10n_bytes=0 | preset1_ok=True | G_tofu=0 H_ratio=[1.4375,1.5000] bbox_clips=0 | violations=0` · `PASS: 0 violations across 4 JSON file(s) (108 prose fields), 36 locale sidecar desc checks, and 1179 GDScript string literals in src/gameplay/session/query_talismans.gd.` | **PASS** |
| 2 | **43-Suite GdUnit4 Sweep (`--jobs 6`)** | `43/43` PASS (`0` err, `0` fail) | `== PASS: 520 cases across 43 units in 6 buckets (jobs=6) | wall 290.3s | serial-sum 971.9s | speedup 3.35x | slowest B03 290.3s (tests/unit/narrative/narrative_chronicle_and_wiki_test.gd (+12 more)) ==` (`EXIT_GDUNIT4=0`; Cycle 13 had `2` fails in `test_cycle4_cast_and_sim.gd`, now PASS) | **PASS** |
| 3 | **Headless UI Crawl (`crawl_ui.gd`)** | `bare_vi=0, bare_en=0, trunc=0, layout=0, runtime=0, orphan=0` | `1103` screens, `bare_vi_in_en=0`, **`bare_en_in_vi=41`** (all `"world legends"`), `annotated_vi_in_en=511`, `truncated_label_count=1425`, `layout=0`, `runtime=0`, `text=41`, `orphan_delta=0` | **CONCERNS** |
| 4a | **Phase 2 Macro & `era2_distinct_count`** | `22/22` P2; `era2_distinct_count >= 3` | **`22/22`** `P2=T`; std 6-seed **`era2_distinct_count = 4`** (demon_tide, immortal_ascendance, waning_qi, warring_sects) | **PASS** |
| 4b | **4-Seed Preset Authority (`Kendall τ`)** | `τ = 1.000` on `16/16` series (uncapped `permanent_ruins_formed_total`) | **`16/16`** series `τ = 1.000` (C13: `15/16` tied at 128 cap) | **PASS** |
| 4c | **KD Equilibrium (End & All-Checkpoint)** | End & ALL checkpoints in `[198,242]` | End: **`22/22`**; All-checkpoint: **`22/22`** (`156/156` checkpoints) | **PASS** |
| 4d | **Save/Reload Bit-Identity (`4 x 22 = 88`)** | `88/88` `lvr` · `88/88` `r2r` | **`87/88` `lvr` · `88/88` `r2r`** (`cycle14-turbulent_jianghu-seed23-200y` failed `lvr` at `s=500->516`, `r2r=True`; both mortal seeds `4/4`) | **FAIL** |
| 4e | **8-Column Bio Relationship Integrity** | `0x8` across all bios (`ov/dup/sd/swd/swsp/rem/swk/mdk`) | `35,040` bios: `ov=0, dup=0, sd=0, swd=0, swsp=0, rem=0, swk=0, mdk=9` (all 7 C13 cols now `0`; new `mdk=9` across 5 runs) | **CONCERNS** |
| 4f | **`AC-NA-19` Distinct Milestone Kinds** | `p50 >= 6` on `22/22` runs | **`22/22`** PASS (`p50`: `8.0-8.0`, `mean`: `6.46-7.52`; `milestones_lived_distinct_p50`: `5.0-5.0`, `mean`: `4.36-4.82`) | **PASS** |
| 4g | **Watched Gap (`<=25y`) & 3 `AC-OG-30` Bands** | `22/22` `wmax<=25y`; `0`-w `[2,8]`/`[2,10]` chaos, `4`-w `[7,14]`, `16`-w `[12,28]` | `wmax<=25y`: **`22/22`** (max `20.00y` mortal, `13.00y` obs); `0`-w: **`21/22`** (`95/96`); `4`-w: **`19/22`** (`93/96`); `16`-w: **`22/22`** (`96/96`) | **CONCERNS** |
| 4h | **HT Turnover, Hegemon & Cataclysmic Cap** | Std 6: `ht_turn>=2`, `heg>=1`; cat `ratio<=4.5` | Std `ht_turn>=2`: **`6/6`**; Std `heg>=1`: **`6/6`**; cat max ratio: **`1.64`** | **PASS** |
| 4i | **Prose Lints, `bio_vi` & Top-50 Semantic Audit** | `lint=0`, `bio_vi=0`, `sem=0`, `shat_t6=0`, `dup_ruin=0` | `lint=2` (`peaceful_dao-seed23`: `headlines_en_vi_scene_mismatch=1`), **`bio_vi=1`** (`cataclysmic_chaos-seed23`), **`sem=0`** (C13: `1`), `shat_t6=0`, `dup_ruin=0` (`verbatim_bio_body_reuse=79` tracked separately) | **CONCERNS** |
| 4j | **Save-Size Budget (`<= 45.0 MiB` UTF-8, incl. 2x `Y1600`)** | All `93` checkpoints real `utf8_mib <= 45.0` | `22/22` runs `<= 45.0 MiB` (`missing_utf8=0`); max **`44.41 MiB`** (`cycle14-standard-seed23-400y:Y400_s1600`, headroom `0.59 MiB`; `seed23-400y:Y300_s1200` load `2.09s > 2.0s`) | **PASS** |
| 4k | **4-Way Parallel `--god-rollback-soak`** | `4/4` sweeps `all_ok=True`, `orphans=0`, `gap<=1e-5` | `all_ok=False` (`0/4` sweeps True); `140/140` ops `apply_ok=True`/`rb_hash=True`/`rep_hash=True`, `failed_ops=[]`, `orphans=0`, `reported==scanned==2.34e-07`, **but** `33/35` ops/sweep + `evict_d1` hit 4-season `create_divine_checkpoint` cooldown (`created=False`) | **FAIL** |
| 4l | **Mortal Mode Succession (2 Seeds)** | `mortal_successions >= 1` on both seeds | `seed11`: **`1`** (`played=457`, `post_death=343`, `fail=['no_heirs']`); `seed23`: **`2`** (`played=800`, `post_death=0`, `fail=[]`) | **PASS** |
| 5 | **30 Live Vulkan Forward+ PNGs** | `30/30` fresh, `stale=0`, `occ=0`, `vi_leaks=0` | `SUMMARY: PNG_COUNT=30 STALE_COUNT=0 ZERO_COUNT=0 BAD_RUNS=0 TOTAL_WALL_S=341.67 STALE=[] ZERO=[]` · `vi_realm_lineage_leaks=0` (p3) · **`p4-12b` `occluded_sect_labels=0 (buildings=0 routes=0)`** · 18/18 EN+VI visual checks clean (minor uncoalesced `Drop Relic Lure`/`Bless Bloodline` feed cards noted) | **PASS** |
| 6a | **`[preset.1]` Windows Release Export & PCK Audit** | `ok=true`, `failures=0`, `stock_exit=1` | `ok=True`, `failures=0`, `files=18031`, `bytes=2840948602`, `stock_exit=1` (`export_wall_s=39.92s`) | **PASS** |
| 6b | **Release Smoke (`release_template`)** | `AC-OG-25` all pass; late `>=4.5 s/s`, `p99<=250ms`, RSS `<=2.2 GiB` | `AC-OG-25` **`5.74 s/s`** (`ov=44/50`, contender `s=6`); early `ratings=off` ticker/wall `p99=269.6/272.3ms`; late **`5.56 s/s`**, ticker/wall `p99=222.5/313.0ms`; `S8.3` late mean/p99 `27.41/52.07ms`; RSS `1374.1` -> **`2532.5 MB`**; `Y1400 load` `[0.632, 0.611, 0.633]s` | **CONCERNS** |

## 2. All 22 Fresh Wave 14B Soak Runs (Full Metrics)

| Run | `sr/r2r` | `money_gap` | `P2` | Wars/Shat/Sch/Ruins_perm | Heg (`maxR`) | Era #2 | `KD` end (`in/tot`) | Seasonal `NA` | `HT` (`asc/dth/min`) | `AC-NA-19` (`p50/mean` · `ms`) | `W_max` | `lint` (`verb`) | `sem` (`shat_t6/dup_ruin`) | `bio_vi` | Rel 8-col (`ov/dup/sd/swd/swsp/rem/swk/mdk`) | Max UTF-8 MiB |
|---|---:|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `cycle14-standard-seed11-200y` | `4/4`/`4/4` | `2.93e-07` | `T` | `21/4/7/21` | `5` (`1.15`) | `waning_qi` | `217` (`7/7`) | `47-62` | `2/2/3` | `8.0/7.38` (`ms=5.0/4.70`) | `11.50y` | `0` (`7`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/1` | `38.47` |
| `cycle14-standard-seed11-400y` | `4/4`/`4/4` | `3.46e-07` | `T` | `33/5/9/33` | `8` (`1.50`) | `waning_qi` | `220` (`8/8`) | `47-62` | `3/3/3` | `8.0/7.06` (`ms=5.0/4.70`) | `11.50y` | `0` (`7`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/2` | `43.24` |
| `cycle14-standard-seed23-200y` | `4/4`/`4/4` | `2.43e-07` | `T` | `69/9/8/50` | `5` (`1.49`) | `warring_sects` | `206` (`7/7`) | `43-57` | `3/3/3` | `8.0/7.31` (`ms=5.0/4.69`) | `11.75y` | `0` (`2`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `39.81` |
| `cycle14-standard-seed23-400y` | `4/4`/`4/4` | `4.48e-07` | `T` | `160/25/19/110` | `13` (`1.87`) | `warring_sects` | `214` (`8/8`) | `43-57` | `3/3/3` | `8.0/7.03` (`ms=5.0/4.70`) | `11.75y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `44.41` |
| `cycle14-standard-seed37-200y` | `4/4`/`4/4` | `3.12e-07` | `T` | `40/7/7/34` | `7` (`1.20`) | `immortal_ascendance` | `210` (`7/7`) | `47-65` | `1/1/3` | `8.0/7.30` (`ms=5.0/4.71`) | `11.50y` | `0` (`4`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/1` | `38.67` |
| `cycle14-standard-seed41-200y` | `4/4`/`4/4` | `3.05e-07` | `T` | `38/8/8/26` | `7` (`1.03`) | `waning_qi` | `215` (`7/7`) | `47-59` | `2/3/2` | `8.0/7.30` (`ms=5.0/4.73`) | `12.50y` | `0` (`2`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `38.85` |
| `cycle14-standard-seed53-200y` | `4/4`/`4/4` | `2.71e-07` | `T` | `41/8/8/27` | `1` (`1.28`) | `demon_tide` | `211` (`7/7`) | `47-64` | `1/1/4` | `8.0/7.36` (`ms=5.0/4.73`) | `12.50y` | `0` (`4`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `38.70` |
| `cycle14-standard-seed71-200y` | `4/4`/`4/4` | `2.26e-07` | `T` | `63/9/9/50` | `9` (`1.14`) | `immortal_ascendance` | `214` (`7/7`) | `49-64` | `1/2/3` | `8.0/7.32` (`ms=5.0/4.74`) | `12.00y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `39.71` |
| `cycle14-mortal-seed11-200y` | `4/4`/`4/4` | `2.00e-07` | `T` | `57/9/8/39` | `5` (`1.61`) | `waning_qi` | `215` (`7/7`) | `47-69` | `1/1/4` | `8.0/7.40` (`ms=5.0/4.76`) | `20.00y` | `0` (`4`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `41.01` |
| `cycle14-mortal-seed23-200y` | `4/4`/`4/4` | `3.68e-07` | `T` | `25/3/7/21` | `2` (`1.16`) | `warring_sects` | `221` (`7/7`) | `45-61` | `4/3/3` | `8.0/7.39` (`ms=5.0/4.81`) | `19.25y` | `0` (`5`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `42.08` |
| `cycle14-peaceful_dao-seed11-200y` | `4/4`/`4/4` | `3.07e-07` | `T` | `0/0/4/4` | `2` (`1.18`) | `immortal_ascendance` | `220` (`7/7`) | `48-65` | `2/1/3` | `8.0/7.48` (`ms=5.0/4.82`) | `12.50y` | `0` (`4`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `37.55` |
| `cycle14-turbulent_jianghu-seed11-200y` | `4/4`/`4/4` | `7.41e-07` | `T` | `144/18/16/103` | `12` (`1.24`) | `warring_sects` | `217` (`7/7`) | `46-59` | `1/2/3` | `8.0/7.02` (`ms=5.0/4.73`) | `11.00y` | `0` (`2`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `40.55` |
| `cycle14-cataclysmic_chaos-seed11-200y` | `4/4`/`4/4` | `4.79e-07` | `T` | `179/28/22/128` | `15` (`1.17`) | `waning_qi` | `215` (`7/7`) | `45-61` | `1/0/4` | `8.0/6.47` (`ms=5.0/4.38`) | `10.50y` | `0` (`5`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `44.27` |
| `cycle14-peaceful_dao-seed23-200y` | `4/4`/`4/4` | `2.69e-07` | `T` | `0/0/3/4` | `2` (`1.38`) | `golden_trade` | `221` (`7/7`) | `45-62` | `3/2/3` | `8.0/7.41` (`ms=5.0/4.72`) | `13.00y` | `1` (`5`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `37.36` |
| `cycle14-turbulent_jianghu-seed23-200y` | `3/4`/`4/4` | `1.35e-06` | `T` | `174/18/15/99` | `8` (`1.62`) | `demon_tide` | `213` (`7/7`) | `45-56` | `2/3/3` | `8.0/7.06` (`ms=5.0/4.62`) | `11.50y` | `0` (`2`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `40.62` |
| `cycle14-cataclysmic_chaos-seed23-200y` | `4/4`/`4/4` | `7.21e-07` | `T` | `212/28/24/120` | `10` (`1.34`) | `immortal_ascendance` | `214` (`7/7`) | `45-62` | `2/1/4` | `8.0/6.56` (`ms=5.0/4.53`) | `10.75y` | `1` (`2`) | `0` (`0/0`) | `1` | `0/0/0/0/0/0/0/0` | `43.16` |
| `cycle14-peaceful_dao-seed37-200y` | `4/4`/`4/4` | `2.51e-07` | `T` | `2/0/5/5` | `1` (`1.34`) | `immortal_ascendance` | `217` (`7/7`) | `49-70` | `2/1/3` | `8.0/7.52` (`ms=5.0/4.81`) | `11.75y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `37.24` |
| `cycle14-turbulent_jianghu-seed37-200y` | `4/4`/`4/4` | `4.48e-07` | `T` | `134/18/15/100` | `10` (`1.91`) | `warring_sects` | `220` (`7/7`) | `48-66` | `3/2/3` | `8.0/7.05` (`ms=5.0/4.70`) | `11.25y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/2` | `41.00` |
| `cycle14-cataclysmic_chaos-seed37-200y` | `4/4`/`4/4` | `7.48e-07` | `T` | `199/28/22/111` | `9` (`1.64`) | `waning_qi` | `221` (`7/7`) | `43-53` | `5/4/2` | `8.0/6.55` (`ms=5.0/4.46`) | `10.50y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `42.74` |
| `cycle14-peaceful_dao-seed71-200y` | `4/4`/`4/4` | `2.89e-07` | `T` | `1/0/3/4` | `4` (`1.28`) | `golden_trade` | `221` (`7/7`) | `49-66` | `2/1/4` | `8.0/7.50` (`ms=5.0/4.77`) | `11.75y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/3` | `37.42` |
| `cycle14-turbulent_jianghu-seed71-200y` | `4/4`/`4/4` | `9.35e-07` | `T` | `161/18/18/85` | `9` (`1.38`) | `demon_tide` | `217` (`7/7`) | `47-58` | `3/3/4` | `8.0/7.06` (`ms=5.0/4.67`) | `11.25y` | `0` (`6`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `40.23` |
| `cycle14-cataclysmic_chaos-seed71-200y` | `4/4`/`4/4` | `2.50e-07` | `T` | `207/24/20/145` | `17` (`1.60`) | `demon_tide` | `216` (`7/7`) | `38-52` | `3/2/3` | `8.0/6.46` (`ms=5.0/4.36`) | `11.00y` | `0` (`0`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `43.47` |

- **8-column Bio Rel totals across `35,040` sampled bios:** `ov=0, dup=0, sd=0, swd=0, swsp=0, rem=0, swk=0, mdk=9`.
  - Rel violation `cycle14-standard-seed11-200y`: `[{'eid': 'e166880', 'kind': 'master_disciple_kill_without_fallout', 'partner_id': 'p699', 'pid': 'p1972', 'year': 1312}]`
  - Rel violation `cycle14-standard-seed11-400y`: `[{'eid': 'e166880', 'kind': 'master_disciple_kill_without_fallout', 'partner_id': 'p699', 'pid': 'p1972', 'year': 1312}, {'eid': 'e202455', 'kind': 'master_disciple_kill_without_fallout', 'partner_id': 'p465', 'pid': 'p457', 'year': 1341}]`
  - Rel violation `cycle14-standard-seed37-200y`: `[{'eid': 'e247324', 'kind': 'master_disciple_kill_without_fallout', 'partner_id': 'p376', 'pid': 'p17', 'year': 1378}]`
  - Rel violation `cycle14-turbulent_jianghu-seed37-200y`: `[{'eid': 'e69200', 'kind': 'master_disciple_kill_without_fallout', 'partner_id': 'p1005', 'pid': 'p21', 'year': 1243}, {'eid': 'e139009', 'kind': 'master_disciple_kill_without_fallout', 'partner_id': 'p1969', 'pid': 'p23', 'year': 1287}]`
  - Rel violation `cycle14-peaceful_dao-seed71-200y`: `[{'eid': 'e29944', 'kind': 'master_disciple_kill_without_fallout', 'partner_id': 'p1997', 'pid': 'p1995', 'year': 1222}, {'eid': 'e55630', 'kind': 'master_disciple_kill_without_fallout', 'partner_id': 'p383', 'pid': 'p378', 'year': 1238}, {'eid': 'e50232', 'kind': 'master_disciple_kill_without_fallout', 'partner_id': 'p867', 'pid': 'p85', 'year': 1234}]`
  - Lint violation `cycle14-peaceful_dao-seed23-200y`: `{'headlines_en_vi_scene_mismatch': 1}`
  - Lint violation `cycle14-cataclysmic_chaos-seed23-200y`: `{'random_cast_bios_vi_in_en_leaks': 1}`
  - `bio_vi` violation `cycle14-cataclysmic_chaos-seed23-200y`: `[{'eid': 'e138758', 'en': 'The legendary artifact Flag of the Ecliptic (Hoàng Đạo Kỳ) passed from Tô Tinh Nghi to Thẩm Bắc Thần.', 'kind': 'vi_in_en', 'pid': 'p376'}]`
  - **`lvr` failure `cycle14-turbulent_jianghu-seed23-200y`:** `s=500->end=516`, `s1_div=[]`, `end_div=['events', 'items', 'lineages', 'markets', 'people', 'ratings', 'regions', 'sects', 'session_meta', 'ties', 'world_other']`, `r2r=True`
- **Mortal mode telemetry (`cycle14-mortal-seed11-200y`):** `{"last_heir_source": "player_action_adopt", "mortal_breakthrough_attempts": 6, "mortal_breakthrough_successes": 0, "mortal_heirs_seen_at_death": 1, "mortal_karma_at_death": 0, "mortal_post_death_observer_seasons": 343, "mortal_seasons_played": 457, "mortal_status_at_death": "succession", "mortal_succession_fail_reasons": ["no_heirs"], "mortal_successions": 1, "organic_disciples_seen": 0, "player_action_attempts": 1, "player_action_children_adopted": 1, "player_action_dao_lu_formed": 0, "player_action_disciples_recruited": 0, "player_action_fail_reasons": [], "player_action_refused": 0}`
- **Mortal mode telemetry (`cycle14-mortal-seed23-200y`):** `{"last_heir_source": "player_action_adopt", "mortal_breakthrough_attempts": 9, "mortal_breakthrough_successes": 0, "mortal_heirs_seen_at_death": 2, "mortal_karma_at_death": 0, "mortal_post_death_observer_seasons": 0, "mortal_seasons_played": 800, "mortal_status_at_death": "succession", "mortal_succession_fail_reasons": [], "mortal_successions": 2, "organic_disciples_seen": 0, "player_action_attempts": 4, "player_action_children_adopted": 4, "player_action_dao_lu_formed": 0, "player_action_disciples_recruited": 0, "player_action_fail_reasons": [], "player_action_refused": 0}`
- **Standard 6-seed HT turnover values:** `[('seed11', 4), ('seed23', 6), ('seed37', 2), ('seed41', 5), ('seed53', 2), ('seed71', 3)]` · **Hegemon changes:** `[('seed11', 5), ('seed23', 5), ('seed37', 7), ('seed41', 7), ('seed53', 1), ('seed71', 9)]`

## 3. `Era #2` Archetypes Per Preset & Across 6 Standard 200y Seeds

- **Standard 6 seeds `era2_distinct_count` = `4`**: `seed11` -> `waning_qi`, `seed23` -> `warring_sects`, `seed37` -> `immortal_ascendance`, `seed41` -> `waning_qi`, `seed53` -> `demon_tide`, `seed71` -> `immortal_ascendance`
- **`peaceful_dao`** (`2` distinct): `seed11` -> `immortal_ascendance`, `seed23` -> `golden_trade`, `seed37` -> `immortal_ascendance`, `seed71` -> `golden_trade`
- **`standard`** (`3` distinct): `seed11` -> `waning_qi`, `seed23` -> `warring_sects`, `seed37` -> `immortal_ascendance`, `seed71` -> `immortal_ascendance`
- **`turbulent_jianghu`** (`2` distinct): `seed11` -> `warring_sects`, `seed23` -> `demon_tide`, `seed37` -> `warring_sects`, `seed71` -> `demon_tide`
- **`cataclysmic_chaos`** (`3` distinct): `seed11` -> `waning_qi`, `seed23` -> `immortal_ascendance`, `seed37` -> `waning_qi`, `seed71` -> `demon_tide`

## 4. Per-Checkpoint Save Sizes (Real `utf8_mib` / `gzip_mib` / `load_s`, `93` Checkpoints, `missing_utf8=0`)

| Run | Checkpoints |
|---|---|
| `cycle14-standard-seed11-200y` | `Y0_s0`: `19.31/2.27 MiB (0.61s)` · `Y60_s240`: `34.28/4.14 MiB (0.87s)` · `Y100_s400`: `37.08/4.48 MiB (1.78s)` · `Y180_s720`: `37.89/4.63 MiB (1.43s)` · `Y200_s800`: `38.47/4.68 MiB (1.10s)` |
| `cycle14-standard-seed11-400y` | `Y0_s0`: `19.31/2.27 MiB (0.72s)` · `Y60_s240`: `34.28/4.14 MiB (0.87s)` · `Y100_s400`: `37.08/4.48 MiB (1.32s)` · `Y200_s800`: `38.47/4.68 MiB (1.67s)` · `Y300_s1200`: `40.41/4.89 MiB (1.73s)` · `Y400_s1600`: `43.24/5.17 MiB (1.36s)` |
| `cycle14-standard-seed23-200y` | `Y0_s0`: `19.28/2.27 MiB (0.59s)` · `Y60_s240`: `34.91/4.18 MiB (0.95s)` · `Y100_s400`: `37.47/4.50 MiB (1.33s)` · `Y200_s800`: `39.81/4.79 MiB (1.66s)` |
| `cycle14-standard-seed23-400y` | `Y0_s0`: `19.28/2.27 MiB (0.75s)` · `Y60_s240`: `34.91/4.18 MiB (0.94s)` · `Y100_s400`: `37.47/4.50 MiB (1.46s)` · `Y200_s800`: `39.81/4.79 MiB (1.53s)` · `Y300_s1200`: `41.59/4.97 MiB (2.09s)` · `Y400_s1600`: `44.41/5.25 MiB (1.99s)` |
| `cycle14-standard-seed37-200y` | `Y0_s0`: `19.26/2.27 MiB (0.52s)` · `Y60_s240`: `34.31/4.13 MiB (0.96s)` · `Y100_s400`: `37.22/4.49 MiB (1.35s)` · `Y200_s800`: `38.67/4.68 MiB (1.31s)` |
| `cycle14-standard-seed41-200y` | `Y0_s0`: `19.29/2.27 MiB (0.53s)` · `Y60_s240`: `34.43/4.13 MiB (0.94s)` · `Y100_s400`: `37.13/4.46 MiB (1.27s)` · `Y200_s800`: `38.85/4.69 MiB (1.20s)` |
| `cycle14-standard-seed53-200y` | `Y0_s0`: `19.26/2.26 MiB (0.55s)` · `Y60_s240`: `34.35/4.13 MiB (1.00s)` · `Y100_s400`: `36.89/4.44 MiB (1.25s)` · `Y200_s800`: `38.70/4.68 MiB (1.29s)` |
| `cycle14-standard-seed71-200y` | `Y0_s0`: `19.28/2.27 MiB (0.54s)` · `Y60_s240`: `34.42/4.14 MiB (0.96s)` · `Y100_s400`: `37.35/4.49 MiB (1.08s)` · `Y200_s800`: `39.71/4.78 MiB (1.41s)` |
| `cycle14-mortal-seed11-200y` | `Y0_s0`: `20.08/2.45 MiB (0.54s)` · `Y60_s240`: `36.87/4.73 MiB (1.47s)` · `Y100_s400`: `40.16/5.13 MiB (1.93s)` · `Y200_s800`: `41.01/4.93 MiB (1.36s)` |
| `cycle14-mortal-seed23-200y` | `Y0_s0`: `20.05/2.45 MiB (0.52s)` · `Y60_s240`: `36.73/4.72 MiB (1.34s)` · `Y100_s400`: `40.49/5.15 MiB (1.90s)` · `Y200_s800`: `42.08/5.36 MiB (1.47s)` |
| `cycle14-peaceful_dao-seed11-200y` | `Y0_s0`: `19.31/2.27 MiB (0.51s)` · `Y60_s240`: `33.86/4.10 MiB (0.97s)` · `Y100_s400`: `36.71/4.46 MiB (1.25s)` · `Y200_s800`: `37.55/4.59 MiB (1.14s)` |
| `cycle14-turbulent_jianghu-seed11-200y` | `Y0_s0`: `19.31/2.27 MiB (0.57s)` · `Y60_s240`: `35.83/4.25 MiB (1.14s)` · `Y100_s400`: `38.08/4.54 MiB (1.45s)` · `Y200_s800`: `40.55/4.84 MiB (1.65s)` |
| `cycle14-cataclysmic_chaos-seed11-200y` | `Y0_s0`: `19.31/2.27 MiB (0.77s)` · `Y60_s240`: `36.37/4.27 MiB (1.09s)` · `Y100_s400`: `40.13/4.67 MiB (1.76s)` · `Y200_s800`: `44.27/5.08 MiB (1.74s)` |
| `cycle14-peaceful_dao-seed23-200y` | `Y0_s0`: `19.28/2.27 MiB (0.49s)` · `Y60_s240`: `33.83/4.09 MiB (0.95s)` · `Y100_s400`: `36.53/4.44 MiB (0.94s)` · `Y200_s800`: `37.36/4.58 MiB (1.51s)` |
| `cycle14-turbulent_jianghu-seed23-200y` | `Y0_s0`: `19.28/2.27 MiB (0.55s)` · `Y60_s240`: `35.26/4.22 MiB (1.08s)` · `Y100_s400`: `38.72/4.60 MiB (1.40s)` · `Y200_s800`: `40.62/4.81 MiB (1.85s)` |
| `cycle14-cataclysmic_chaos-seed23-200y` | `Y0_s0`: `19.28/2.27 MiB (0.74s)` · `Y60_s240`: `36.68/4.32 MiB (0.99s)` · `Y100_s400`: `39.17/4.58 MiB (1.69s)` · `Y200_s800`: `43.16/4.99 MiB (1.73s)` |
| `cycle14-peaceful_dao-seed37-200y` | `Y0_s0`: `19.26/2.27 MiB (0.51s)` · `Y60_s240`: `33.65/4.08 MiB (1.01s)` · `Y100_s400`: `36.28/4.42 MiB (1.30s)` · `Y200_s800`: `37.24/4.58 MiB (1.42s)` |
| `cycle14-turbulent_jianghu-seed37-200y` | `Y0_s0`: `19.26/2.27 MiB (0.54s)` · `Y60_s240`: `36.02/4.28 MiB (1.08s)` · `Y100_s400`: `37.73/4.51 MiB (1.40s)` · `Y200_s800`: `41.00/4.87 MiB (1.79s)` |
| `cycle14-cataclysmic_chaos-seed37-200y` | `Y0_s0`: `19.26/2.27 MiB (0.74s)` · `Y60_s240`: `36.24/4.27 MiB (1.03s)` · `Y100_s400`: `39.20/4.57 MiB (1.53s)` · `Y200_s800`: `42.74/4.96 MiB (1.56s)` |
| `cycle14-peaceful_dao-seed71-200y` | `Y0_s0`: `19.28/2.27 MiB (0.58s)` · `Y60_s240`: `33.84/4.08 MiB (0.96s)` · `Y100_s400`: `36.20/4.40 MiB (1.30s)` · `Y200_s800`: `37.42/4.58 MiB (1.43s)` |
| `cycle14-turbulent_jianghu-seed71-200y` | `Y0_s0`: `19.28/2.27 MiB (0.51s)` · `Y60_s240`: `35.59/4.25 MiB (1.04s)` · `Y100_s400`: `38.03/4.54 MiB (1.35s)` · `Y200_s800`: `40.23/4.80 MiB (1.61s)` |
| `cycle14-cataclysmic_chaos-seed71-200y` | `Y0_s0`: `19.28/2.27 MiB (0.54s)` · `Y60_s240`: `36.41/4.28 MiB (1.17s)` · `Y100_s400`: `39.07/4.57 MiB (1.49s)` · `Y200_s800`: `43.47/5.03 MiB (1.44s)` |

- Note: Checkpoints with `load_s > 2.0s`: `[('cycle14-standard-seed23-400y', 'Y300_s1200', 2.091)]` (informational; save-size budget `<= 45.0 MiB` passes `93/93`).

## 5. All Three `AC-OG-30` Full-50y Auto-Pause Bands (incl. `[2, 10]` Chaos Rule)

- Rule in `tools/qa/phase4_gate2_soak.gd:5279-5287` (`_ac_og_30_target_band`): `watch_count == 0` uses **`[2, 10]`** for `turbulent_jianghu` and `cataclysmic_chaos`, and **`[2, 8]`** for `peaceful_dao` / `standard` / `mortal`; `watch_count == 4` uses `[7, 14]`; `watch_count == 16` uses `[12, 28]`.

| Run | Preset | `0`-watched (in/tot · mean · band · windows) | `4`-watched (in/tot · mean · band · windows) | `16`-watched (in/tot · mean · band · windows · refills) |
|---|---|---|---|---|
| `cycle14-standard-seed11-200y` | `standard` | `4/4` · `4.25` · `[2, 8]` (Y1200_1250:3, Y1250_1300:3, Y1300_1350:6, Y1350_1400:5) | `4/4` · `9.75` · `[7, 14]` (Y1200_1250:9, Y1250_1300:8, Y1300_1350:12, Y1350_1400:10) | `4/4` · `21.5` · `[12, 28]` (Y1200_1250:19, Y1250_1300:22, Y1300_1350:23, Y1350_1400:22; refills=`57`) |
| `cycle14-standard-seed11-400y` | `standard` | `8/8` · `3.25` · `[2, 8]` (Y1200_1250:3, Y1250_1300:3, Y1300_1350:6, Y1350_1400:5, Y1400_1450:2, Y1450_1500:2, Y1500_1550:3, Y1550_1600:2) | `8/8` · `8.88` · `[7, 14]` (Y1200_1250:9, Y1250_1300:8, Y1300_1350:12, Y1350_1400:10, Y1400_1450:9, Y1450_1500:8, Y1500_1550:8, Y1550_1600:7) | `8/8` · `18.63` · `[12, 28]` (Y1200_1250:19, Y1250_1300:22, Y1300_1350:23, Y1350_1400:22, Y1400_1450:13, Y1450_1500:17, Y1500_1550:16, Y1550_1600:17; refills=`74`) |
| `cycle14-standard-seed23-200y` | `standard` | `4/4` · `6.25` · `[2, 8]` (Y1200_1250:4, Y1250_1300:8, Y1300_1350:7, Y1350_1400:5, Y1400_1450:1) | `4/4` · `10.25` · `[7, 14]` (Y1200_1250:8, Y1250_1300:9, Y1300_1350:14, Y1350_1400:9, Y1400_1450:1) | `4/4` · `21.75` · `[12, 28]` (Y1200_1250:19, Y1250_1300:23, Y1300_1350:22, Y1350_1400:23; refills=`47`) |
| `cycle14-standard-seed23-400y` | `standard` | `8/8` · `5.75` · `[2, 8]` (Y1200_1250:4, Y1250_1300:8, Y1300_1350:7, Y1350_1400:5, Y1400_1450:6, Y1450_1500:5, Y1500_1550:6, Y1550_1600:5) | `8/8` · `10.13` · `[7, 14]` (Y1200_1250:8, Y1250_1300:9, Y1300_1350:14, Y1350_1400:9, Y1400_1450:13, Y1450_1500:8, Y1500_1550:10, Y1550_1600:10) | `8/8` · `21.13` · `[12, 28]` (Y1200_1250:19, Y1250_1300:23, Y1300_1350:22, Y1350_1400:23, Y1400_1450:21, Y1450_1500:21, Y1500_1550:21, Y1550_1600:18, Y1600_1650:1; refills=`70`) |
| `cycle14-standard-seed37-200y` | `standard` | `4/4` · `4.0` · `[2, 8]` (Y1200_1250:2, Y1250_1300:6, Y1300_1350:4, Y1350_1400:4) | `4/4` · `9.0` · `[7, 14]` (Y1200_1250:7, Y1250_1300:7, Y1300_1350:12, Y1350_1400:10) | `4/4` · `19.5` · `[12, 28]` (Y1200_1250:19, Y1250_1300:21, Y1300_1350:20, Y1350_1400:18; refills=`39`) |
| `cycle14-standard-seed41-200y` | `standard` | `4/4` · `4.5` · `[2, 8]` (Y1200_1250:3, Y1250_1300:6, Y1300_1350:3, Y1350_1400:6) | `4/4` · `9.5` · `[7, 14]` (Y1200_1250:7, Y1250_1300:9, Y1300_1350:12, Y1350_1400:10) | `4/4` · `18.5` · `[12, 28]` (Y1200_1250:15, Y1250_1300:20, Y1300_1350:23, Y1350_1400:16; refills=`48`) |
| `cycle14-standard-seed53-200y` | `standard` | `4/4` · `4.0` · `[2, 8]` (Y1200_1250:4, Y1250_1300:3, Y1300_1350:5, Y1350_1400:4) | `3/4` · `8.25` · `[7, 14]` (Y1200_1250:9, Y1250_1300:4, Y1300_1350:10, Y1350_1400:10) | `4/4` · `21.0` · `[12, 28]` (Y1200_1250:21, Y1250_1300:23, Y1300_1350:19, Y1350_1400:21; refills=`41`) |
| `cycle14-standard-seed71-200y` | `standard` | `4/4` · `4.25` · `[2, 8]` (Y1200_1250:5, Y1250_1300:4, Y1300_1350:3, Y1350_1400:5) | `4/4` · `10.0` · `[7, 14]` (Y1200_1250:11, Y1250_1300:8, Y1300_1350:11, Y1350_1400:10) | `4/4` · `20.25` · `[12, 28]` (Y1200_1250:22, Y1250_1300:21, Y1300_1350:21, Y1350_1400:17; refills=`41`) |
| `cycle14-mortal-seed11-200y` | `standard` | `4/4` · `5.0` · `[2, 8]` (Y1200_1250:4, Y1250_1300:5, Y1300_1350:5, Y1350_1400:5, Y1400_1450:1) | `4/4` · `10.75` · `[7, 14]` (Y1200_1250:9, Y1250_1300:11, Y1300_1350:11, Y1350_1400:11, Y1400_1450:1) | `4/4` · `23.0` · `[12, 28]` (Y1200_1250:20, Y1250_1300:25, Y1300_1350:21, Y1350_1400:25, Y1400_1450:1; refills=`58`) |
| `cycle14-mortal-seed23-200y` | `standard` | `4/4` · `4.25` · `[2, 8]` (Y1200_1250:4, Y1250_1300:6, Y1300_1350:3, Y1350_1400:4) | `4/4` · `8.0` · `[7, 14]` (Y1200_1250:8, Y1250_1300:7, Y1300_1350:8, Y1350_1400:9) | `4/4` · `19.0` · `[12, 28]` (Y1200_1250:20, Y1250_1300:18, Y1300_1350:17, Y1350_1400:19, Y1400_1450:2; refills=`33`) |
| `cycle14-peaceful_dao-seed11-200y` | `peaceful_dao` | `3/4` · `2.5` · `[2, 8]` (Y1200_1250:1, Y1250_1300:2, Y1300_1350:5, Y1350_1400:2) | `3/4` · `8.0` · `[7, 14]` (Y1200_1250:7, Y1250_1300:6, Y1300_1350:11, Y1350_1400:8) | `4/4` · `20.25` · `[12, 28]` (Y1200_1250:16, Y1250_1300:21, Y1300_1350:23, Y1350_1400:21; refills=`48`) |
| `cycle14-turbulent_jianghu-seed11-200y` | `turbulent_jianghu` | `4/4` · `5.0` · `[2, 10]` (Y1200_1250:2, Y1250_1300:8, Y1300_1350:4, Y1350_1400:6) | `4/4` · `10.0` · `[7, 14]` (Y1200_1250:8, Y1250_1300:11, Y1300_1350:10, Y1350_1400:11) | `4/4` · `22.0` · `[12, 28]` (Y1200_1250:21, Y1250_1300:24, Y1300_1350:24, Y1350_1400:19; refills=`53`) |
| `cycle14-cataclysmic_chaos-seed11-200y` | `cataclysmic_chaos` | `4/4` · `6.25` · `[2, 10]` (Y1200_1250:6, Y1250_1300:8, Y1300_1350:6, Y1350_1400:5) | `4/4` · `10.75` · `[7, 14]` (Y1200_1250:12, Y1250_1300:10, Y1300_1350:10, Y1350_1400:11) | `4/4` · `23.75` · `[12, 28]` (Y1200_1250:25, Y1250_1300:28, Y1300_1350:21, Y1350_1400:21; refills=`68`) |
| `cycle14-peaceful_dao-seed23-200y` | `peaceful_dao` | `4/4` · `2.5` · `[2, 8]` (Y1200_1250:2, Y1250_1300:3, Y1300_1350:3, Y1350_1400:2) | `4/4` · `10.5` · `[7, 14]` (Y1200_1250:12, Y1250_1300:9, Y1300_1350:13, Y1350_1400:8) | `4/4` · `20.75` · `[12, 28]` (Y1200_1250:17, Y1250_1300:23, Y1300_1350:24, Y1350_1400:19; refills=`47`) |
| `cycle14-turbulent_jianghu-seed23-200y` | `turbulent_jianghu` | `4/4` · `5.75` · `[2, 10]` (Y1200_1250:5, Y1250_1300:6, Y1300_1350:6, Y1350_1400:6) | `4/4` · `10.25` · `[7, 14]` (Y1200_1250:8, Y1250_1300:11, Y1300_1350:12, Y1350_1400:10) | `4/4` · `23.5` · `[12, 28]` (Y1200_1250:21, Y1250_1300:23, Y1300_1350:24, Y1350_1400:26; refills=`49`) |
| `cycle14-cataclysmic_chaos-seed23-200y` | `cataclysmic_chaos` | `4/4` · `6.25` · `[2, 10]` (Y1200_1250:4, Y1250_1300:8, Y1300_1350:6, Y1350_1400:7) | `4/4` · `11.0` · `[7, 14]` (Y1200_1250:10, Y1250_1300:11, Y1300_1350:12, Y1350_1400:11) | `4/4` · `24.0` · `[12, 28]` (Y1200_1250:23, Y1250_1300:26, Y1300_1350:25, Y1350_1400:22; refills=`52`) |
| `cycle14-peaceful_dao-seed37-200y` | `peaceful_dao` | `4/4` · `3.0` · `[2, 8]` (Y1200_1250:3, Y1250_1300:3, Y1300_1350:3, Y1350_1400:2, Y1400_1450:1) | `4/4` · `8.5` · `[7, 14]` (Y1200_1250:7, Y1250_1300:7, Y1300_1350:10, Y1350_1400:9, Y1400_1450:1) | `4/4` · `20.25` · `[12, 28]` (Y1200_1250:20, Y1250_1300:17, Y1300_1350:24, Y1350_1400:20; refills=`47`) |
| `cycle14-turbulent_jianghu-seed37-200y` | `turbulent_jianghu` | `4/4` · `6.25` · `[2, 10]` (Y1200_1250:4, Y1250_1300:6, Y1300_1350:9, Y1350_1400:6) | `4/4` · `10.5` · `[7, 14]` (Y1200_1250:9, Y1250_1300:11, Y1300_1350:13, Y1350_1400:9) | `4/4` · `22.25` · `[12, 28]` (Y1200_1250:23, Y1250_1300:26, Y1300_1350:21, Y1350_1400:19; refills=`50`) |
| `cycle14-cataclysmic_chaos-seed37-200y` | `cataclysmic_chaos` | `4/4` · `7.5` · `[2, 10]` (Y1200_1250:5, Y1250_1300:8, Y1300_1350:10, Y1350_1400:7) | `4/4` · `10.75` · `[7, 14]` (Y1200_1250:10, Y1250_1300:11, Y1300_1350:12, Y1350_1400:10) | `4/4` · `24.0` · `[12, 28]` (Y1200_1250:25, Y1250_1300:28, Y1300_1350:23, Y1350_1400:20; refills=`55`) |
| `cycle14-peaceful_dao-seed71-200y` | `peaceful_dao` | `4/4` · `3.5` · `[2, 8]` (Y1200_1250:4, Y1250_1300:4, Y1300_1350:3, Y1350_1400:3) | `3/4` · `7.75` · `[7, 14]` (Y1200_1250:10, Y1250_1300:6, Y1300_1350:7, Y1350_1400:8) | `4/4` · `18.25` · `[12, 28]` (Y1200_1250:19, Y1250_1300:18, Y1300_1350:18, Y1350_1400:18; refills=`36`) |
| `cycle14-turbulent_jianghu-seed71-200y` | `turbulent_jianghu` | `4/4` · `6.5` · `[2, 10]` (Y1200_1250:6, Y1250_1300:7, Y1300_1350:7, Y1350_1400:5, Y1400_1450:1) | `4/4` · `9.75` · `[7, 14]` (Y1200_1250:12, Y1250_1300:8, Y1300_1350:9, Y1350_1400:10) | `4/4` · `21.75` · `[12, 28]` (Y1200_1250:24, Y1250_1300:21, Y1300_1350:22, Y1350_1400:20; refills=`52`) |
| `cycle14-cataclysmic_chaos-seed71-200y` | `cataclysmic_chaos` | `4/4` · `6.5` · `[2, 10]` (Y1200_1250:6, Y1250_1300:6, Y1300_1350:7, Y1350_1400:7) | `4/4` · `10.0` · `[7, 14]` (Y1200_1250:12, Y1250_1300:11, Y1300_1350:8, Y1350_1400:9) | `4/4` · `23.5` · `[12, 28]` (Y1200_1250:26, Y1250_1300:28, Y1300_1350:21, Y1350_1400:19; refills=`60`) |

## 6. 4-Seed Preset Authority Matrix (`Kendall τ`, `16` Series, Uncapped `permanent_ruins_formed_total`)

| Seed | Metric | `[peaceful_dao, standard, turbulent_jianghu, cataclysmic_chaos]` | `τ` |
|---:|---|---|---:|
| `11` | `wars` (`wars_declared_total`) | `[0, 21, 144, 179]` | **`1.000`** |
| `11` | `shatters` (`organic_sect_shatters`) | `[0, 4, 18, 28]` | **`1.000`** |
| `11` | `schisms` (`organic_sect_schisms`) | `[4, 7, 16, 22]` | **`1.000`** |
| `11` | `ruins_perm` (`permanent_ruins_formed_total`) | `[4, 21, 103, 128]` | **`1.000`** |
| `23` | `wars` (`wars_declared_total`) | `[0, 69, 174, 212]` | **`1.000`** |
| `23` | `shatters` (`organic_sect_shatters`) | `[0, 9, 18, 28]` | **`1.000`** |
| `23` | `schisms` (`organic_sect_schisms`) | `[3, 8, 15, 24]` | **`1.000`** |
| `23` | `ruins_perm` (`permanent_ruins_formed_total`) | `[4, 50, 99, 120]` | **`1.000`** |
| `37` | `wars` (`wars_declared_total`) | `[2, 40, 134, 199]` | **`1.000`** |
| `37` | `shatters` (`organic_sect_shatters`) | `[0, 7, 18, 28]` | **`1.000`** |
| `37` | `schisms` (`organic_sect_schisms`) | `[5, 7, 15, 22]` | **`1.000`** |
| `37` | `ruins_perm` (`permanent_ruins_formed_total`) | `[5, 34, 100, 111]` | **`1.000`** |
| `71` | `wars` (`wars_declared_total`) | `[1, 63, 161, 207]` | **`1.000`** |
| `71` | `shatters` (`organic_sect_shatters`) | `[0, 9, 18, 24]` | **`1.000`** |
| `71` | `schisms` (`organic_sect_schisms`) | `[3, 9, 18, 20]` | **`1.000`** |
| `71` | `ruins_perm` (`permanent_ruins_formed_total`) | `[4, 50, 85, 145]` | **`1.000`** |

- Perfect `τ = 1.000`: **`16/16`** (`permanent_ruins_formed_total` is uncapped, eliminating the Cycle 13 `128`-cap tie on `seed 11`).

## 7. 4-Way Parallel `--god-rollback-soak` (`cycle14-god-rollback-soak.json`)

- **Overall `all_ok`:** `False` · **`reported_max_money_gap_abs`:** `2.336746547371149e-07` · **`scanned_entry_max_money_gap_abs`:** `2.336746547371149e-07` (exact 1:1 match: `True`) · **`max_orphaned_ripples`:** `0` · **`wall_s`:** `918.96`
- **`early_s11`:** `all_ok=False`, `decrees=25/25`, `seeds=10/10`, `apply_ok=35/35`, `rb_hash=35/35`, `rep_hash=35/35`, `ok_ops=['decree:grant_stones', 'decree:shatter_sect']`, `checkpoint_created_normal_path=False` on `33/35`, `batch_ok=False` (`failed_ops=[]`, `rb_match=True`, `rep_match=True`, `batch_rb_gap=8.495408110320568e-08`, `batch_rep_gap=4.086177796125412e-08`), `evict_ok=False` (`all_applied=True`, `all_created_normal_path=False`, `oldest_evicted=True`, `created=[False, True, True, True]`, `evict_gap=4.1676685214042664e-08`), `reported_max_gap=8.495408110320568e-08`, `scanned_entry_max_gap=8.495408110320568e-08` (match=`True`), `orphans=0`, `wall_s=508.17`
- **`early_s23`:** `all_ok=False`, `decrees=25/25`, `seeds=10/10`, `apply_ok=35/35`, `rb_hash=35/35`, `rep_hash=35/35`, `ok_ops=['decree:grant_stones', 'decree:shatter_sect']`, `checkpoint_created_normal_path=False` on `33/35`, `batch_ok=False` (`failed_ops=[]`, `rb_match=True`, `rep_match=True`, `batch_rb_gap=6.289337761700153e-08`, `batch_rep_gap=4.054163582623005e-08`), `evict_ok=False` (`all_applied=True`, `all_created_normal_path=False`, `oldest_evicted=True`, `created=[False, True, True, True]`, `evict_gap=3.090826794505119e-08`), `reported_max_gap=6.437767297029495e-08`, `scanned_entry_max_gap=6.437767297029495e-08` (match=`True`), `orphans=0`, `wall_s=506.65000000000003`
- **`early_s37`:** `all_ok=False`, `decrees=25/25`, `seeds=10/10`, `apply_ok=35/35`, `rb_hash=35/35`, `rep_hash=35/35`, `ok_ops=['decree:grant_stones', 'decree:shatter_sect']`, `checkpoint_created_normal_path=False` on `33/35`, `batch_ok=False` (`failed_ops=[]`, `rb_match=True`, `rep_match=True`, `batch_rb_gap=3.4633558243513107e-09`, `batch_rep_gap=3.3993273973464966e-08`), `evict_ok=False` (`all_applied=True`, `all_created_normal_path=False`, `oldest_evicted=True`, `created=[False, True, True, True]`, `evict_gap=6.606569513678551e-09`), `reported_max_gap=7.249764166772366e-08`, `scanned_entry_max_gap=7.249764166772366e-08` (match=`True`), `orphans=0`, `wall_s=510.17`
- **`late_y1380_s11`:** `all_ok=False`, `decrees=25/25`, `seeds=10/10`, `apply_ok=35/35`, `rb_hash=35/35`, `rep_hash=35/35`, `ok_ops=['decree:grant_stones', 'decree:shatter_sect']`, `checkpoint_created_normal_path=False` on `33/35`, `batch_ok=False` (`failed_ops=[]`, `rb_match=True`, `rep_match=True`, `batch_rb_gap=2.0157312974333763e-07`, `batch_rep_gap=9.409268386662006e-08`), `evict_ok=False` (`all_applied=True`, `all_created_normal_path=False`, `oldest_evicted=True`, `created=[False, True, True, True]`, `evict_gap=3.68745531886816e-08`), `reported_max_gap=2.336746547371149e-07`, `scanned_entry_max_gap=2.336746547371149e-07` (match=`True`), `orphans=0`, `wall_s=901.01`
- **Root cause of `all_ok=False`:** `src/gameplay/session/game_session.gd:14946-14985` (`create_divine_checkpoint`) enforces `min_seasons = 4` cooldown for non-destructive decrees (`DESTRUCTIVE_DECREE_REASONS = ["shatter_sect", "force_era_shift"]`). After `grant_stones` creates the first checkpoint at season `t`, `rollback_last_divine_checkpoint` + `session.load_dict(baseline_snap, false, true)` preserves the checkpoint metadata so `elapsed_seasons == 0 < 4` for the next 33/35 ops (`23` decrees + `10` story seeds), `batch_sequence`, and `evict_d1` (`evict_d2/d3/d4` succeed after advancing 4 seasons each). All `140/140` ops across all 4 sweeps passed `apply_ok=True`, `apply_reason=""`, `rollback_hash_match=True`, `replay_hash_match=True`, `orphans=0`, and `money_gap <= 2.34e-07` — including `late_y1380_s11` `bless_bloodline`, `rise_of_new_dynasty`, and `batch_sequence` (`failed_ops=[]`).

## 8. Headless UI Crawl (`ui-crawl-cycle14-grand-sim-2026-12-23.json`)

- **Summary line:** `UI_CRAWL_SUMMARY screens=1103 text_findings=41 (bare_vi_in_en=0 annotated_vi_in_en=511 bare_en_in_vi=41) truncated_labels=1425 layout_findings=0 runtime_findings=0 orphan_delta=0 head=e0bed68da7 tree=0875b284fa wall_ms=239929`
- **Screens visited:** `1103`
- **`bare_vi_in_en_count`:** **`0`**
- **`bare_en_in_vi_count`:** **`41`** (all 41 are unlocalized `"world legends"` strings in VI)
- **`annotated_vi_in_en_count`:** `511`
- **`truncated_label_count`:** `1425` (top suites: `[('grand_sim_v2_p4_en_PSEUDO', 383), ('emergent_arcs_en', 191), ('emergent_arcs_en_PSEUDO', 186), ('emergent_arcs_vi', 154), ('mid_en', 88), ('observer_en', 84), ('mid_vi', 73), ('post_load_en', 73)]`)
- **`layout_findings_count`:** `0` · **`text_findings_count`:** `41` · **`runtime_findings_count`:** `0` · **`orphan_delta`:** `0`
- **`bare_en_in_vi` grouped breakdown:**
  - `18x` `LegendsCloseBtn(Button).tooltip`: `world legends in: Close World Legends`
  - `18x` `LegendsTitleLabel(Label)`: `world legends in: World Legends — Thiên Hạ Sử Ký`
  - `3x` `WorldLegendsButton(Button).tooltip`: `world legends in: World Legends (L)`
  - `1x` `WorldLegendsButton(Button)`: `world legends in: World Legends (L)`
  - `1x` `Z1SandboxMenuBtn(Button).tooltip`: `world legends in: Open Thiên Đạo Drawer (G), World Legends (L), or Detach to Observer View.`

## 9. Full 43-Suite GdUnit4 Sweep (`--jobs 6`)

- **`cycle14-gdunit4.log`:** `== PASS: 520 cases across 43 units in 6 buckets (jobs=6) | wall 290.3s | serial-sum 971.9s | speedup 3.35x | slowest B03 290.3s (tests/unit/narrative/narrative_chronicle_and_wiki_test.gd (+12 more)) ==` · `EXIT_GDUNIT4=0`
- All 43 suites (`520/520` cases) PASS with `0` failures and `0` errors (Cycle 13's `test_cycle4_cast_and_sim.gd:446/452` failure is resolved).

## 10. 30 Live Vulkan Forward+ PNGs & Direct Visual Inspection (18 Key EN+VI PNGs)

- **`cycle14-screenshots.log`:** `SUMMARY: PNG_COUNT=30 STALE_COUNT=0 ZERO_COUNT=0 BAD_RUNS=0 TOTAL_WALL_S=341.67 STALE=[] ZERO=[]`
- `P3_QA_INFO [p3-01] vi_realm_lineage_leaks=0`
- `P3_QA_SECT_RGB [p3-01-seed23] s1_9={"s1":"#C41E2A","s2":"#223FA8","s3":"#E0D418","s4":"#7E26AD","s5":"#0A7A72","s6":"#DE6810","s7":"#88B016","s8":"#7C7A72","s9":"#12B0CC"} all_count=50`
- `P3_QA_INFO [p3-05] vi_realm_lineage_leaks=0`
- `P3_QA_INFO [p3-06] vi_realm_lineage_leaks=0`
- `P3_QA_INFO p3-06 incarnate_pid=p1994`
- `P3_QA_INFO p3-08 create_cultivator ok=true`
- `P3_QA_INFO [p3-08] vi_realm_lineage_leaks=0`
- `P3_QA_INFO p3-09 bless_bloodline ok=true`
- `P3_QA_INFO [p3-09] vi_realm_lineage_leaks=0`
- `P3_QA_INFO p3-07 ripples_count=2`
- `P4_QA_INFO git_branch=t3/living-world-grand-sim-depth res=1080 locale=en seed=11`
- `P4_QA_INFO p4-17 year=1201 active_lens=live_dramas drama_pins=31 flashpoints=[{"escalated":true,"kind":"border_feud","place_id":"l874","season":0,"sect_ids":["s4","s7"],"year":1201},{"kind":"prodigy_challenge","person_ids":["p2321","p1590"],"place_id":"l427","season":0,"sect_ids":["s41","s23"],"year":1201}]`
- `P4_QA_INFO [p4-17] occluded_cluster_badges=0`
- `P4_QA_INFO p4-01 active_lens=sect_realms pins=48 z4_w=536.0 legend_mismatches=0 label_overlaps=0 tracked_rgb={ "Thiên Xu Tông": "#C41E2A", "Tùng Đào Cung": "#223FA8", "Lạc Hà Tông": "#E0D418", "Phượng Minh Cung": "#88B016", "Thính Vũ Lâu": "#7E26AD", "Băng Tâm Các": "#0A7A72", "Thúy Vi Tông": "#DE6810" }`
- `P4_QA_SECT_RGB [p4-01-seed11] s1_9={"s1":"#C41E2A","s2":"#223FA8","s3":"#E0D418","s4":"#7E26AD","s5":"#0A7A72","s6":"#DE6810","s7":"#88B016","s8":"#7C7A72","s9":"#12B0CC"} all_count=48`
- `P4_QA_INFO [p4-01] occluded_sect_labels=0 pin_discs=0 travelers=0 buildings=0 routes=0 | occluded_pills=0 pill_trav=0 pill_bld=0 pill_rt=0 | counts(labels=7 pills=6 pins=48 trav=0 bld=21 rt_rects=0 rt_segs=0) map_api=0`
- `P4_QA_INFO p4-03 active_lens=titans_relics pins=37 clusters=-1 all_4_ok=true kinds={ "ht_titan": 4, "na_titan": 14, "relic": 17, "relic_lure": 2 }`
- `P4_QA_INFO [p4-03] occluded_cluster_badges=0`
- `P4_QA_INFO p4-15 colorblind=true active_lens=titans_relics pins=37 all_4_ok=true kinds={ "ht_titan": 4, "na_titan": 14, "relic": 17, "relic_lure": 2 } cb_legend=["ht_titan=#B8142A", "na_titan=#642CA9", "relic=#F2D600", "relic_lure=#56B4E9"]`
- `P4_QA_INFO p4-15b colorblind=true active_lens=sect_realms pins=48 cb_realms=["s1=#005EC2", "s2=#DC8600", "s3=#F8B8D0", "s7=#FFF760", "s4=#1CAEE8", "s5=#661400", "s6=#00926E", "s12=#1C1254", "s9=#5C1432", "minor_sects=#888888"]`
- `P4_QA_INFO p4-05 finder_rows=50 trait=ambitious drama=true sort=momentum compact=false win_w=1328.0`
- `P4_QA_INFO p4-11 checkpoints=1 picker_vis=false picker_sel='' warn_lbl='Rollback will also undo the previous decree from Y1215 (Bless Bloodline) · 4 seasons left.' rollback_disabled=false rollback_icon_real=true warn_visible=true slot=divine_checkpoint_11_86c523e1_1 rollback_text=Rollback (Y1215 · Bless Bloodline)`
- `P4_QA_INFO p4-11b rollback_cb_ok=true rb_btn_exists=true warn_visible_after=false active_toasts_after=1 year=1215`
- `P4_QA_INFO loaded late-game save user://cycle14_saves/gate2_s11_n720 at Y1380`
- `P4_QA_INFO p4-09 year=1380 active_lens=sect_realms pins=68 label_overlaps=0 tracked_rgb={ "Thiên Xu Tông": "#C41E2A", "Thính Vũ Lâu": "#7E26AD", "Lạc Hà Tông": "#E0D418", "Phượng Minh Cung": "#88B016", "Tùng Đào Cung": "#223FA8", "Băng Tâm Các": "#0A7A72" } immutable_rgb_ok=true`
- `P4_QA_INFO [p4-09] occluded_sect_labels=0 pin_discs=0 travelers=0 buildings=0 routes=0 | occluded_pills=0 pill_trav=0 pill_bld=0 pill_rt=0 | counts(labels=9 pills=6 pins=68 trav=0 bld=25 rt_rects=0 rt_segs=0) map_api=0`
- `P4_QA_INFO p4-07 year=1380 wl_tab=ledger mode=pop_realms`
- `P4_QA_INFO p4-10 year=1380 wl_tab=ledger mode=high_realms`
- `P4_QA_INFO p4-12 year=1380 watched=3 watch_btn='' spotlight_cards=3 spotlight_vis=false opened_pid=p1115`
- `P4_QA_INFO p4-12b year=1380 watched=4 z6_open=false spotlight_cards=4 spotlight_vis=true`
- `P4_QA_INFO [p4-12b] occluded_sect_labels=0 pin_discs=0 travelers=0 buildings=0 routes=0 | occluded_pills=0 pill_trav=0 pill_bld=0 pill_rt=0 | counts(labels=9 pills=6 pins=68 trav=1 bld=25 rt_rects=0 rt_segs=4) map_api=0`
- `P4_QA_INFO p4-14 menu_vis=true preset_opt_vis=true selected_preset=turbulent_jianghu items=4`
- `P4_QA_INFO p4-16 parent_master_pick={"children":1,"disciples":2,"masters":1,"parents":1,"pid":"p8771"}`
- `P4_QA_INFO git_branch=t3/living-world-grand-sim-depth res=1080 locale=vi seed=11`
- `P4_QA_INFO p4-04 active_lens=legacy_ruins pins=23 ruins=2 scarred=0 lineages=21`
- `P4_QA_INFO [p4-04] occluded_cluster_badges=0`
- `P4_QA_INFO p4-08 bio_pid=p29 mems=2 gens=3 relatives=17 has_ms=true`
- `P4_QA_INFO loaded late-game VI save user://cycle14_saves/gate2_s11_n720 at Y1380`
- `P4_QA_INFO p4-13 year=1380 active_lens=legacy_ruins pins=35 ruins=12 scarred=0 lineages=23`
- `P4_QA_INFO [p4-13] occluded_cluster_badges=0`
- `P4_QA_INFO [p4-13] occluded_sect_labels=0 pin_discs=0 travelers=0 buildings=0 routes=0 | occluded_pills=0 pill_trav=0 pill_bld=0 pill_rt=0 | counts(labels=9 pills=20 pins=35 trav=0 bld=25 rt_rects=0 rt_segs=0) map_api=0`
- `P4_QA_INFO git_branch=t3/living-world-grand-sim-depth res=720 locale=vi seed=11`
- `P4_QA_INFO p4-02 active_lens=live_dramas pins=47 z4_w=448.0 z1_clock_w=655.0 era_w=122.0 popover_vis=true`
- `P4_QA_INFO p4-06 finder_w=540.0 compact=true drawer_x=864.0 corridor=308.0 viewport_rows=4 tip_opened=true`
- **Direct visual inspection (`read_file`, high resolution, 18 key EN + VI PNGs):**
  1. `p3-01-rules-forge-en-1080p.png`: crisp Rules & Forge tabs, zero clipping, `vi_realm_lineage_leaks=0`, English Spotlight cards with distinct 3rd-line activities (zero subtitle duplication).
  2. `p3-04b-forge-shatter-confirm-vi-1080p.png`: VI `Tiêu Điểm` Spotlight (`Nguyên Anh Trung kỳ` / `Hậu kỳ`, distinct role/activity lines), cinnabar `#84191B` `Phá Diệt Tông Môn` confirm CTA beside Cancel (`Hủy`).
  3. `p3-07-god-ripples-tab-vi-720p.png`: `ripples_count=2`, VI dates `N1201 M1` / `Xuân, năm 1201`, clean `+2` Spotlight pill, zero clipping.
  4. `p4-01-observer-sect-realms-en-1080p.png`: EN **`17.8k SS  7 auc`**, **`+3 ripples` feed coalescing** (`Yên Quang Các`, `Xuyên Lâm Môn`), clean English Spotlight cards with distinct 3rd lines. Minor note: 3 `Drop Relic Lure` + 2 `Bless Bloodline` entries remain individual cards above the coalesced ripple entries, and parenthetical VI relic names truncate with `...`.
  5. `p4-02-live-dramas-and-popover-vi-720p.png`: VI `Tiêu Điểm` Spotlight (`Nguyên Anh Hậu kỳ`, `Hóa Thần Trung kỳ`, `Trưởng bối & người thừa kế · 299/578 tuổi`), `Hạ, năm 1204`, clean Lenses popover, zero overlap.
  6. `p4-04-legacy-ruins-vi-1080p.png`: **`+3 dư chấn` feed coalescing** (`Yên Quang Các`, `Xuyên Lâm Môn`), `17.8k LT 7 đấu giá`, `Hạ · Năm 1215`, clean ruins/lineage pins.
  7. `p4-05-character-finder-en-1080p.png`: EN `17.8k SS  7 auc`, `+3 ripples` coalescing, 50 rows cleanly aligned, zero overlap.
  8. `p4-07-world-ledger-charts-en-1080p.png`: **Empty banner box removed** (clean art header above `ACTIVE DYNAMIC AGE`), crisp era-shaded population/realms chart and Top 6 table.
  9. `p4-08-character-biography-v2-vi-1080p.png`: **Header vs Lineage Tree portrait parity verified 1:1** (`Châu Phi Vân`), VI dates `N1214 Xuân` / `N1205 Hạ`, clean 3-gen tree.
  10. `p4-10-late-game-high-realms-chart-en-1080p.png`: **Empty banner box removed**, crisp dual-axis `CF / NS (L)` vs `DT (R)` Y1200–Y1380 chart.
  11. `p4-11-god-mode-rollback-and-cooldown-en-1080p.png`: Clear rollback warning (`Rollback will also undo the previous decree from Y1215 (Bless Bloodline) · 4 seasons left.`), clean button & icon, distinct Spotlight 3rd lines.
  12. `p4-11b-god-mode-after-rollback-en-1080p.png`: Warning cleared cleanly, `Notice: Rolled back to Year 1215 (Bless Bloodline).` toast centered above legend, zero overlap.
  13. `p4-12-watched-follow-loop-y1380-en-1080p.png`: `15.5k SS  9 auc`, `Watch 3`, readable `MEMORIES TIMELINE (16/16)` for `Sử Hoành Dực`.
  14. `p4-12b-observer-spotlight-strip-y1380-en-1080p.png`: **`occluded_sect_labels=0 (buildings=0 routes=0) | occluded_pills=0`**; all 9 sect labels visually clear of pins/buildings/routes; 4 Spotlight cards show distinct 3rd-line locations/activities.
  15. `p4-15-colorblind-titans-and-realms-en-1080p.png`: high-contrast Okabe-Ito/Tol Titans & Relics palette (`#B8142A`, `#642CA9`, `#F2D600`, `#56B4E9`), crisp legend.
  16. `p4-15b-colorblind-sect-realms-en-1080p.png`: high-contrast distinct Sect Realms CB palette (`#005EC2`, `#DC8600`, `#F8B8D0`, `#FFF760`, `#1CAEE8`, `#661400`, `#00926E`, `#1C1254`, `#5C1432`, `#888888`).
  17. `p4-16-lineage-tree-parent-master-en-1080p.png`: **Header vs Lineage Tree portrait parity verified 1:1** (`Vũ Văn Nhật Minh`), solid bloodline edges & dashed master-disciple edges across 3 generations.
  18. `p4-17-y1201-opening-flashpoint-en-1080p.png`: EN `14.6k SS  12 auc`, `occluded_cluster_badges=0`, clean Live Dramas flashpoints & Spotlight cards.

## 11. Windows `[preset.1]` Release Export & `release_template` Smoke

- **Stock `[preset.1]` export (`cycle14-export-verify.json`):** `ok=True`, `failures=0`, `files=18031`, `total=2.65 GiB (2709.34 MiB, 2,840,948,602 B)`, `export_wall_s=39.92s`, `stock_exit=1` (``)
- **Release smoke (`cycle14-release-smoke.json`):** `build_kind=release_template`, `backend=native`, `smoke_exit=0`, `smoke_wall_s=94.73s`, `smoke_stderr_bytes=0`, `worldgen_s=4.75s`
  - Early `Y1201` `ratings=on`: **`5.66 s/s`**, `S8.3 mean/p99 = 25.91 / 53.77 ms`, `ticker mean/p99 = 142.6 / 212.0 ms`, `obs_wall p99 = 293.347 ms`
  - Early `Y1201` `ratings=off`: **`6.30 s/s`**, `S8.3 mean/p99 = 23.74 / 42.12 ms`, `ticker mean/p99 = 154.2 / 269.6 ms`, `obs_wall p99 = 272.303 ms`
  - **`AC-OG-25`:** `{"contender_entered_season": 6, "contender_entered_strides": 2, "contender_pid": "p57", "observer_40s_wall_s": 6.97, "observer_seasons_per_s": 5.74, "pass_contender_le_2_strides": true, "pass_overlap_ge_42": true, "pass_throughput_ge_4_5": true, "reference_40s_wall_s": 34.128, "reference_seasons_per_s": 1.18, "top50_overlap": 44, "top50_size": 50}`
  - **`Y1400 load`:** `{"meta": {"active_arcs": 70, "events_count": 18520, "items_count": 13376, "living_cultivators": 4996, "memory": {"memory_rss_mb": 2532.54, "memory_static_mb": 0.0, "memory_static_peak_mb": 0.0, "system_physical_mb": 63033.36}, "mode": null, "people_total": 14863, "season": 0, "year": 1400}, "save_dir": "user://cycle14_saves", "save_slot": "gate2_s11_n800", "stats_s": {"max": 0.633, "mean": 0.625, "min": 0.611, "n": 3, "p5": 0.611, "p50": 0.632, "p95": 0.633, "p99": 0.633}, "trials": [{"error": "", "load_s": 0.632, "ok": true, "trial": 1}, {"error": "", "load_s": 0.611, "ok": true, "trial": 2}, {"error": "", "load_s": 0.633, "ok": true, "trial": 3}]}`
  - Late `Y1380` `ratings=on`: **`5.56 s/s`**, `S8.3 mean/p99 = 27.41 / 52.07 ms`, `ticker mean/p99 = 148.8 / 222.5 ms`, `obs_wall p99 = 313.015 ms`
  - RSS: `Y1201 = 1374.09 MB` -> `Y1400 = 2532.54 MB`

## 12. Honest Summary of Residual `FAIL` & `CONCERNS` (Why Overall Verdict Is Not `PASS`)

### `FAIL` Rows
1. **Save/Reload Bit-Identity (`87/88` `lvr`, `88/88` `r2r`):** `cycle14-turbulent_jianghu-seed23-200y` failed `save_reload_continue_bit_identical` at `s=500->516` (`s1_div=[]`, `end_div=['events', 'items', 'lineages', 'markets', 'people', 'ratings', 'regions', 'sects', 'session_meta', 'ties', 'world_other']`, `r2r=True`). Both mortal seeds passed `4/4`.
2. **4-Way Parallel `--god-rollback-soak` (`all_ok=False`, `0/4` sweeps True):** `33/35` ops/sweep + `evict_d1` hit the 4-season `create_divine_checkpoint` cooldown preserved across `load_dict(baseline_snap)` (`game_session.gd:14946-14985`). All `140/140` ops passed `apply_ok=True`, `rb_hash=True`, `rep_hash=True`, `orphans=0`, `gap <= 2.34e-07`.

### `CONCERNS` Rows
3. **UI Crawl (`bare_en_in_vi=41`, `truncated_label_count=1425`):** `bare_vi_in_en=0`, `layout=0`, `runtime=0`, `orphan_delta=0`; all `41` `bare_en_in_vi` hits are unlocalized `"world legends"` labels/tooltips in VI; `annotated_vi_in_en=511` and `1425` truncated labels remain (top suite: `('grand_sim_v2_p4_en_PSEUDO', 383)`).
4. **8-Column Bio Rel (`35,040` bios):** all 7 Cycle 13 columns are now `0` (`ov/dup/sd/swd/swsp/rem/swk = 0`), **but** the new 8th column `mdk` (`master_disciple_kill_without_fallout`) recorded **`9`** violations across 5 runs.
5. **`AC-OG-30` bands:** `0`-w **`21/22`** (OOB: `['cycle14-peaceful_dao-seed11-200y']`), `4`-w **`19/22`** (OOB: `['cycle14-standard-seed53-200y', 'cycle14-peaceful_dao-seed11-200y', 'cycle14-peaceful_dao-seed71-200y']`), `16`-w **`22/22`** (`96/96`).
6. **Prose `lint=2`, `bio_vi=1`, `verbatim_bio_body_reuse=79`:** `peaceful_dao-seed23-200y` reported `headlines_en_vi_scene_mismatch=1`; `cataclysmic_chaos-seed23-200y` reported `bio_vi=1` (`Flag of the Ecliptic (Hoàng Đạo Kỳ)`). `sem=0`, `shat_t6=0`, `dup_ruin=0`.
7. **Release smoke perf & RSS:** `AC-OG-25` passed (`5.74 s/s`), late throughput passed (`5.56 s/s`), and late pure `ticker p99 = 222.5 ms` (`<= 250 ms`), **but** late `obs_wall p99 = 313.0 ms` (`> 250 ms`), early `ratings=off` `ticker/wall p99 = 269.6/272.3 ms` (`> 250 ms`), and `Y1400 RSS = 2532.54 MB` (`> 2,252.8 MB` / `2.2 GiB`).

## 13. Clean-Checkout Verification Notes

- Every text file copied into `production/qa/evidence/grand-sim-v2/cycle14-reports/` was normalized to **UTF-8 LF (`\n`, zero `\r\n`) BEFORE SHA-256 hashing** (including UTF-16LE BOM `cycle14-crawl-ui.log` decoded cleanly to UTF-8 LF).
- `cycle14-verification-manifest.json` uses LF line endings and records `verified_code_head`, `verified_code_tree`, `git_branch`, all files in `cycle14-reports/`, all 30 PNGs, and all 4 native DLLs.
- `export_presets.cfg` restored byte-for-byte after temporary `[preset.2]` `SmokeProbe` export; temp export dir removed via `shutil.rmtree`; `default_bus_layout.tres` verified untouched.
