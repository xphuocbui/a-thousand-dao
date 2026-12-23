# Cycle 15 (Wave 15B) Consolidated Final Verification Gate Report — Living World Grand-Sim v2 (2026-12-23)

- **Date:** 2026-12-23
- **Branch:** `t3/living-world-grand-sim-depth`
- **`CODE_HEAD` (`git_head`):** `c3797e2554bbbfcdd88a043dd01fd32abe53135a`
- **`CODE_TREE` (`git_write_tree`):** `9142a2c5f53cfd69932a9dad86cf2b5784da37fc` (mismatches across `24/24` emitted JSON artifacts: **`0`**)
- **Overall Mechanical Verdict:** **`FAIL`** *(PASS=6, CONCERNS=8, FAIL=5; ANY `CONCERNS` or `FAIL` prevents `PASS`; zero relabelling.)*
- **Soak Matrix Scope Note:** **`21/22`** soaks completed on `c3797e2554`; the 22nd soak (`mortal-seed11-200y`) was **skipped per user operational instruction** after timing out at `3600s` under 8-way contention (stopped during solo retry, partial log removed, never retried).
- **Tracked Clean-Checkout Reports Dir:** `production/qa/evidence/grand-sim-v2/cycle15-reports/`
- **Tracked SHA-256 Manifest:** `production/qa/evidence/grand-sim-v2/cycle15-verification-manifest.json`
- **Native Cores (gitignored per `ADR-0015`):**
  - `world_core.windows.template_debug.x86_64.dll`: `4,298,752 B` · SHA-256 `1DA08CBC0B9D373A3442D1EC36B1E456149AFCC1DC5F98199235F26AEDEA0652`
  - `world_core.windows.template_release.x86_64.dll`: `4,107,776 B` · SHA-256 `214D5FB56EE2840C4D79E3FAD13E2D7293ECC8117399EAE3D562A65F8F56F150`
  - `fight_core.windows.template_debug.x86_64.dll`: `2,471,424 B` · SHA-256 `3C7B5AA09DB80467C540237D68224E5187C0483B36E6D5EEC42BD672F7A6CE72`
  - `fight_core.windows.template_release.x86_64.dll`: `2,217,984 B` · SHA-256 `BBCB5C89FC92033E0B5880F0E3E5B351D3C814C19026CF6B6A361E203746B681`

## 1. Mechanical Gate Summary Table

| # | Gate | Target | Cycle 15 Result | Verdict |
|---|---|---|---|---|
| 0 | **Same-Tree Guarantee** | `0` `git_head`/`git_write_tree`/`git_branch` mismatches | `0` mismatches across `24/24` emitted JSON artifacts (`c3797e25` / `9142a2c5` / `t3/living-world-grand-sim-depth`); `cycle15-release-smoke.json` not emitted due to `0xc0000005` crash | **PASS** |
| 1 | **`check.py` (18/18) & CI Gate Suite** | `0/0/0/0/0/0` (`check.py`, `run_l10n_ci`, `check_file_sizes`, `check_data_refs`, `prose_tokens`, `registry.sh`) | `SUMMARY: CHECK=0 L10N=0 FILE_SIZES=0 DATA_REFS=0 PROSE=0 REGISTRY=0 WALL_S=60.69` — `check: 18 passed, 0 failed, 0 skipped` · `5039` UI keys `1.0000/1.0000`, `0` violations · `347` files `0` violations · `26/26` `data_refs` (`126,669` IDs) · `0` prose violations · `0` registry issues | **PASS** |
| 2 | **FULL GdUnit4 Sweep (`--all --jobs 8`)** | `102/102` buckets PASS (`0` err, `0` fail, `0` crash, `0` orphan) | **`102/102` buckets PASS, `4,136` cases across `476` units** (`wall 779.1s`, `serial-sum 5879.8s`, `speedup 7.55x`, `EXIT_GDUNIT4=0`, `0` FAIL/ERROR/orphan/crash lines) | **PASS** |
| 3 | **Headless UI Crawl (`crawl_ui.gd`)** | `bare_vi=0, bare_en=0, trunc=0, layout=0, runtime=0, orphan=0` | `1103` screens, **`bare_vi_in_en=0`**, **`bare_en_in_vi=0`** (C14: `41`), `text_findings=0`, `annotated_vi_in_en=511`, **`truncated_label_count=1431`**, `layout=0`, `runtime=0`, `orphan_delta=0`, `nul_stderr=0` | **CONCERNS** |
| 4a | **Phase 2 Macro & `era2_distinct_count`** | `22/22` P2; `era2_distinct_count >= 3` | **`21/21`** completed runs `P2=T` (`mortal-s11` skipped); std 6-seed **`era2_distinct_count = 5`** (demon_tide, golden_trade, immortal_ascendance, waning_qi, warring_sects) | **CONCERNS** |
| 4b | **4-Seed Preset Authority (`Kendall τ`)** | `τ = 1.000` on `16/16` series | **`14/16`** series `τ = 1.000` | **FAIL** |
| 4c | **KD Equilibrium (End & All-Checkpoint)** | End & ALL checkpoints in `[198,242]` | End: **`21/21`**; All-checkpoint: **`21/21`** (`149/149` checkpoints; `mortal-s11` skipped) | **CONCERNS** |
| 4d | **Save/Reload Bit-Identity (`4 x 21 = 84`)** | `84/84` `lvr` · `84/84` `r2r` | **`82/84` `lvr` · `84/84` `r2r`** (`20/20` observer runs `4/4`! Failure: `cycle15-mortal-seed23-200y` split(s) listed below) | **FAIL** |
| 4e | **8-Column Bio Relationship Integrity** | `0x8` across all bios (`ov/dup/sd/swd/swsp/rem/swk/mdk`) | `33,199` bios: `ov=0, dup=1, sd=0, swd=0, swsp=0, rem=0, swk=0, mdk=1` (C14: `mdk=9`) | **CONCERNS** |
| 4f | **`AC-NA-19` Distinct Milestone Kinds** | `p50 >= 6` on completed runs | **`21/21`** PASS (`p50`: `8.0-8.0`, `mean`: `6.41-7.55`; `ms_lived`: `p50 4.0-5.0`, `mean 4.35-4.85`; `mortal-s11` skipped) | **CONCERNS** |
| 4g | **Watched Gap (`<=25y`) & 3 `AC-OG-30` Bands** | `wmax<=25y`; `0`-w `[2,8]`/`[2,10]` chaos, `4`-w `[7,14]`, `16`-w `[12,28]` | `wmax<=25y`: **`21/21`** (max `17.00y` mortal, `13.25y` obs); `0`-w: **`20/21`** (`91/92`); `4`-w: **`19/21`** (`90/92`); `16`-w: **`21/21`** (`92/92`) | **CONCERNS** |
| 4h | **HT Turnover, Hegemon & Cataclysmic Cap** | Std 6: `ht_turn>=2`, `heg>=1`; cat `ratio<=4.5` | Std `ht_turn>=2`: **`6/6`**; Std `heg>=1`: **`6/6`**; cat max ratio: **`7.06`** | **FAIL** |
| 4i | **Prose Lints, `bio_vi` & Top-50 Semantic Audit** | `lint=0`, `bio_vi=0`, `sem=0`, `shat_t6=0`, `dup_ruin=0` | `lint=0`, `bio_vi=0`, `sem=0`, `shat_t6=0`, `dup_ruin=0` (`verbatim_bio_body_reuse=33` tracked separately) | **PASS** |
| 4j | **Save-Size Budget (`<= 45.0 MiB` UTF-8, incl. 2x `Y1600`)** | All `89` checkpoints real `utf8_mib <= 45.0` | **`21/21` completed runs `<= 45.0 MiB`** (`over_45=0`); max **`38.43 MiB`** (`cycle15-standard-seed23-400y:Y400_s1600`, C14: `44.41 MiB`, headroom **`6.57 MiB`**; `load_s > 2.0s`: `2`; `mortal-s11` skipped) | **CONCERNS** |
| 4k | **4-Way Parallel `--god-rollback-soak`** | `4/4` `all_ok=True`, `140/140` `created=True`/`rb`/`rep`, `orphans=0`, `gap<=1e-6` | **`4/4` sweeps `all_ok=True`**, **`140/140` `apply_ok`**, **`140/140` `checkpoint_created_normal_path=True`**, **`140/140` `rb_hash`**, **`140/140` `rep_hash`**, `batch_ok=4/4`, `evict_ok=4/4`, `orphans=0`, **`max_gap=1.377e-07`** | **PASS** |
| 4l | **Mortal Mode Succession (2 Seeds)** | `mortal_successions >= 1` on both seeds | `seed23`: **`3`** (`played=800`, `post_death=0`, `nul_stderr=0`, `fail=[]`); `seed11`: **SKIPPED per user instruction** | **CONCERNS** |
| 5 | **30 Live Vulkan Forward+ PNGs** | `30/30` fresh, `stale=0`, `bad_runs=0` | **`29/30` fresh (`p3-*`, `p4-en-1080`, `p4-vi-1080`, `p4-02` refreshed); `p4-vi-720` crashed deterministically twice (`rc=3221225501`, signal 4 in `input_guards.gd:55` `ime_get_text()`) leaving `p4-06` stale from Cycle 14** | **FAIL** |
| 6a | **`[preset.1]` Windows Release Export & PCK Audit** | `ok=true`, `failures=0`, `stock_exit=1` | `ok=True`, `failures=0`, `files=18031`, `bytes=2841010530`, **`stock_exit=1`** (`export_wall_s=94.33s`, `CFG_DIFF_EMPTY=True`, `TEMP_DIRS_LEFT=0`) | **PASS** |
| 6b | **Release Smoke (`release_template`)** | `smoke_exit=0`, `AC-OG-25` pass, `late>=4.5 s/s`, `p99<=250ms`, `RSS<=2.2 GiB` | `mem_y1201=1083.02 MB` (C14: `1374.09 MB`), `early_on=5.22 s/s` (`tick p99=198.2ms`), `early_off=6.12 s/s` (`tick p99=244.4ms`), **THEN `SMOKE_EXIT=3221225477` (`0xc0000005` AV in `msvcrt.dll+0x7b7c0`) at `90.54s` before `smoke_raw.json` was written** | **FAIL** |

## 2. All 21 Completed Wave 15B Soak Runs (Full Metrics; `mortal-seed11-200y` Skipped Per User Instruction)

| Run | `sr/r2r` | `money_gap` | `P2` | Wars/Shat/Sch/Ruins_perm | Heg (`maxR`) | Era #2 | `KD` end (`in/tot`) | Seasonal `NA` | `HT` (`asc/dth/min`) | `AC-NA-19` (`p50/mean` · `ms`) | `W_max` | `lint` (`verb`) | `sem` (`shat_t6/dup_ruin`) | `bio_vi` | Rel 8-col (`ov/dup/sd/swd/swsp/rem/swk/mdk`) | Max UTF-8 MiB |
|---|---:|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `cycle15-standard-seed11-200y` | `4/4`/`4/4` | `3.82e-07` | `T` | `59/11/9/48` | `6` (`1.02`) | `immortal_ascendance` | `215` (`7/7`) | `48-64` | `3/2/4` | `8.0/7.36` (`ms=5.0/4.75`) | `11.75y` | `0` (`1`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `35.22` |
| `cycle15-standard-seed11-400y` | `4/4`/`4/4` | `4.60e-07` | `T` | `140/22/20/102` | `11` (`2.66`) | `immortal_ascendance` | `218` (`8/8`) | `48-64` | `4/3/4` | `8.0/7.05` (`ms=5.0/4.76`) | `11.75y` | `0` (`1`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `38.04` |
| `cycle15-standard-seed23-200y` | `4/4`/`4/4` | `2.22e-07` | `T` | `77/11/9/63` | `8` (`1.32`) | `warring_sects` | `213` (`7/7`) | `44-55` | `2/2/3` | `8.0/7.27` (`ms=5.0/4.62`) | `11.25y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `34.55` |
| `cycle15-standard-seed23-400y` | `4/4`/`4/4` | `4.34e-07` | `T` | `166/23/21/113` | `18` (`1.07`) | `warring_sects` | `217` (`8/8`) | `44-55` | `3/3/3` | `8.0/6.97` (`ms=5.0/4.65`) | `11.25y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/1` | `38.43` |
| `cycle15-standard-seed37-200y` | `4/4`/`4/4` | `2.67e-07` | `T` | `32/5/7/25` | `5` (`1.20`) | `golden_trade` | `217` (`7/7`) | `46-64` | `2/1/3` | `8.0/7.30` (`ms=5.0/4.75`) | `11.25y` | `0` (`0`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `33.39` |
| `cycle15-standard-seed41-200y` | `4/4`/`4/4` | `2.66e-07` | `T` | `44/7/8/35` | `8` (`1.40`) | `waning_qi` | `213` (`7/7`) | `48-65` | `1/2/3` | `8.0/7.29` (`ms=5.0/4.73`) | `11.25y` | `0` (`1`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `34.24` |
| `cycle15-standard-seed53-200y` | `4/4`/`4/4` | `2.65e-07` | `T` | `38/8/8/27` | `2` (`1.06`) | `demon_tide` | `210` (`7/7`) | `47-68` | `2/1/4` | `8.0/7.34` (`ms=5.0/4.70`) | `11.75y` | `0` (`1`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `33.75` |
| `cycle15-standard-seed71-200y` | `4/4`/`4/4` | `3.52e-07` | `T` | `70/9/8/47` | `6` (`1.92`) | `immortal_ascendance` | `214` (`7/7`) | `48-63` | `3/2/4` | `8.0/7.33` (`ms=5.0/4.76`) | `11.75y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `34.64` |
| `cycle15-mortal-seed23-200y` | `2/4`/`4/4` | `1.89e-07` | `T` | `34/4/7/27` | `3` (`1.21`) | `warring_sects` | `218` (`7/7`) | `48-59` | `1/2/3` | `8.0/7.37` (`ms=5.0/4.85`) | `17.00y` | `0` (`1`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `37.30` |
| `cycle15-peaceful_dao-seed11-200y` | `4/4`/`4/4` | `2.80e-07` | `T` | `2/0/4/5` | `3` (`1.05`) | `immortal_ascendance` | `222` (`7/7`) | `49-65` | `2/1/4` | `8.0/7.43` (`ms=5.0/4.71`) | `12.50y` | `0` (`1`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `32.84` |
| `cycle15-turbulent_jianghu-seed11-200y` | `4/4`/`4/4` | `2.46e-07` | `T` | `152/18/15/96` | `19` (`1.83`) | `waning_qi` | `219` (`7/7`) | `47-57` | `3/3/4` | `8.0/7.03` (`ms=5.0/4.71`) | `11.50y` | `0` (`1`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `36.16` |
| `cycle15-cataclysmic_chaos-seed11-200y` | `4/4`/`4/4` | `3.39e-07` | `T` | `222/29/25/148` | `13` (`1.08`) | `waning_qi` | `218` (`7/7`) | `40-54` | `1/0/4` | `8.0/6.41` (`ms=5.0/4.35`) | `11.00y` | `0` (`1`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `37.89` |
| `cycle15-peaceful_dao-seed23-200y` | `4/4`/`4/4` | `2.72e-07` | `T` | `0/0/3/4` | `2` (`1.16`) | `golden_trade` | `221` (`7/7`) | `47-64` | `2/2/3` | `8.0/7.46` (`ms=5.0/4.74`) | `13.00y` | `0` (`4`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `32.62` |
| `cycle15-turbulent_jianghu-seed23-200y` | `4/4`/`4/4` | `3.78e-07` | `T` | `174/19/15/104` | `16` (`1.10`) | `demon_tide` | `219` (`7/7`) | `43-60` | `2/3/3` | `8.0/7.06` (`ms=5.0/4.60`) | `11.25y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `35.63` |
| `cycle15-cataclysmic_chaos-seed23-200y` | `4/4`/`4/4` | `3.53e-07` | `T` | `134/22/20/116` | `15` (`1.31`) | `warring_sects` | `220` (`7/7`) | `44-57` | `2/1/4` | `8.0/6.58` (`ms=5.0/4.42`) | `10.75y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `37.72` |
| `cycle15-peaceful_dao-seed37-200y` | `4/4`/`4/4` | `3.36e-07` | `T` | `0/0/5/3` | `4` (`1.04`) | `immortal_ascendance` | `218` (`7/7`) | `48-66` | `2/1/3` | `8.0/7.48` (`ms=5.0/4.78`) | `11.75y` | `0` (`2`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `32.79` |
| `cycle15-turbulent_jianghu-seed37-200y` | `4/4`/`4/4` | `4.42e-07` | `T` | `135/16/16/105` | `7` (`1.03`) | `warring_sects` | `222` (`7/7`) | `47-65` | `2/2/3` | `8.0/7.00` (`ms=5.0/4.62`) | `11.25y` | `0` (`0`) | `0` (`0/0`) | `0` | `0/1/0/0/0/0/0/0` | `35.30` |
| `cycle15-cataclysmic_chaos-seed37-200y` | `4/4`/`4/4` | `1.28e-06` | `T` | `160/25/21/91` | `11` (`1.16`) | `waning_qi` | `220` (`7/7`) | `43-55` | `3/3/3` | `8.0/6.53` (`ms=5.0/4.49`) | `10.75y` | `0` (`0`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `36.99` |
| `cycle15-peaceful_dao-seed71-200y` | `4/4`/`4/4` | `3.73e-07` | `T` | `1/0/2/5` | `0` (`1.13`) | `golden_trade` | `219` (`7/7`) | `49-68` | `2/1/4` | `8.0/7.55` (`ms=5.0/4.79`) | `13.25y` | `0` (`1`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `33.09` |
| `cycle15-turbulent_jianghu-seed71-200y` | `4/4`/`4/4` | `8.79e-07` | `T` | `145/20/17/88` | `7` (`1.50`) | `demon_tide` | `208` (`7/7`) | `47-59` | `5/4/3` | `8.0/7.00` (`ms=5.0/4.60`) | `11.25y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `35.05` |
| `cycle15-cataclysmic_chaos-seed71-200y` | `4/4`/`4/4` | `3.43e-07` | `T` | `218/25/18/133` | `13` (`7.06`) | `demon_tide` | `221` (`7/7`) | `42-56` | `2/2/4` | `8.0/6.54` (`ms=4.0/4.39`) | `10.50y` | `0` (`0`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0/0` | `37.36` |

- **8-column Bio Rel totals across `33,199` sampled bios:** `{'ov': 0, 'dup': 1, 'sd': 0, 'swd': 0, 'swsp': 0, 'rem': 0, 'swk': 0, 'mdk': 1}`.
  - Rel violation `cycle15-standard-seed23-400y`: `[{'eid': 'e216421', 'kind': 'master_disciple_kill_without_fallout', 'partner_id': 'p4880', 'pid': 'p1576', 'year': 1350}]`
  - Rel violation `cycle15-turbulent_jianghu-seed37-200y`: `[{'count': 2, 'kind': 'duplicate_same_spouse_marriage', 'partner_id': 'p1665', 'pid': 'p1685'}]`
  - **`lvr` failure `cycle15-mortal-seed23-200y`:** `s=412->end=428`, `lvr=False`, `r2r=True`, `s1_div=[]`, `end_div=['session_meta']`
  - **`lvr` failure `cycle15-mortal-seed23-200y`:** `s=784->end=800`, `lvr=False`, `r2r=True`, `s1_div=['session_meta']`, `end_div=['session_meta']`
- **Mortal mode telemetry (`cycle15-mortal-seed23-200y`, `nul_stderr=0`):** `{"last_heir_source": "player_action_adopt", "mortal_breakthrough_attempts": 10, "mortal_breakthrough_successes": 1, "mortal_heirs_seen_at_death": 8, "mortal_karma_at_death": 2, "mortal_post_death_observer_seasons": 0, "mortal_seasons_played": 800, "mortal_status_at_death": "succession", "mortal_succession_fail_reasons": [], "mortal_successions": 3, "organic_disciples_seen": 0, "player_action_attempts": 33, "player_action_children_adopted": 13, "player_action_dao_lu_formed": 4, "player_action_disciples_recruited": 3, "player_action_fail_reasons": ["refused", "refused", "refused", "refused", "refused", "refused", "refused", "refused", "refused", "refused", "refused", "refused", "refused"], "player_action_refused": 13}`
- **Mortal mode (`cycle15-mortal-seed11-200y`):** **SKIPPED per user operational update** (timed out at `3600s` under 8-way contention; solo retry stopped by parent/user; partial log unlinked).
- **Standard 6-seed HT turnover values:** `[('seed11', 5), ('seed23', 4), ('seed37', 3), ('seed41', 3), ('seed53', 3), ('seed71', 5)]` · **Hegemon changes:** `[('seed11', 6), ('seed23', 8), ('seed37', 5), ('seed41', 8), ('seed53', 2), ('seed71', 6)]`

## 3. `Era #2` Archetypes Per Preset & Across 6 Standard 200y Seeds

- **Standard 6 seeds `era2_distinct_count` = `5`**: `seed11` -> `immortal_ascendance`, `seed23` -> `warring_sects`, `seed37` -> `golden_trade`, `seed41` -> `waning_qi`, `seed53` -> `demon_tide`, `seed71` -> `immortal_ascendance`
- **`peaceful_dao`** (`2` distinct): `seed11` -> `immortal_ascendance`, `seed23` -> `golden_trade`, `seed37` -> `immortal_ascendance`, `seed71` -> `golden_trade`
- **`standard`** (`3` distinct): `seed11` -> `immortal_ascendance`, `seed23` -> `warring_sects`, `seed37` -> `golden_trade`, `seed71` -> `immortal_ascendance`
- **`turbulent_jianghu`** (`3` distinct): `seed11` -> `waning_qi`, `seed23` -> `demon_tide`, `seed37` -> `warring_sects`, `seed71` -> `demon_tide`
- **`cataclysmic_chaos`** (`3` distinct): `seed11` -> `waning_qi`, `seed23` -> `warring_sects`, `seed37` -> `waning_qi`, `seed71` -> `demon_tide`

## 4. Per-Checkpoint Save Sizes (Real `utf8_mib` / `gzip_mib` / `load_s`, `89` Checkpoints)

| Run | Checkpoints |
|---|---|
| `cycle15-standard-seed11-200y` | `Y0_s0`: `17.86/2.31 MiB (0.58s)` · `Y60_s240`: `31.17/4.21 MiB (1.08s)` · `Y100_s400`: `33.52/4.57 MiB (1.36s)` · `Y180_s720`: `34.08/4.72 MiB (1.74s)` · `Y200_s800`: `35.22/4.84 MiB (1.33s)` |
| `cycle15-standard-seed11-400y` | `Y0_s0`: `17.86/2.31 MiB (0.59s)` · `Y60_s240`: `31.17/4.21 MiB (1.07s)` · `Y100_s400`: `33.52/4.57 MiB (1.34s)` · `Y200_s800`: `35.22/4.84 MiB (1.83s)` · `Y300_s1200`: `36.04/5.00 MiB (1.89s)` · `Y400_s1600`: `38.04/5.24 MiB (1.50s)` |
| `cycle15-standard-seed23-200y` | `Y0_s0`: `17.83/2.30 MiB (0.47s)` · `Y60_s240`: `31.31/4.21 MiB (0.95s)` · `Y100_s400`: `33.48/4.53 MiB (1.34s)` · `Y200_s800`: `34.55/4.78 MiB (1.52s)` |
| `cycle15-standard-seed23-400y` | `Y0_s0`: `17.83/2.30 MiB (0.57s)` · `Y60_s240`: `31.31/4.21 MiB (1.08s)` · `Y100_s400`: `33.48/4.53 MiB (1.41s)` · `Y200_s800`: `34.37/4.76 MiB (1.77s)` · `Y300_s1200`: `36.58/5.04 MiB (1.79s)` · `Y400_s1600`: `38.43/5.28 MiB (2.10s)` |
| `cycle15-standard-seed37-200y` | `Y0_s0`: `17.81/2.30 MiB (0.50s)` · `Y60_s240`: `30.92/4.18 MiB (0.89s)` · `Y100_s400`: `33.28/4.53 MiB (1.32s)` · `Y200_s800`: `33.39/4.68 MiB (1.22s)` |
| `cycle15-standard-seed41-200y` | `Y0_s0`: `17.84/2.30 MiB (0.58s)` · `Y60_s240`: `30.61/4.14 MiB (0.96s)` · `Y100_s400`: `33.26/4.53 MiB (1.23s)` · `Y200_s800`: `34.24/4.75 MiB (1.16s)` |
| `cycle15-standard-seed53-200y` | `Y0_s0`: `17.81/2.30 MiB (0.50s)` · `Y60_s240`: `30.98/4.18 MiB (0.85s)` · `Y100_s400`: `33.29/4.52 MiB (1.40s)` · `Y200_s800`: `33.75/4.70 MiB (1.22s)` |
| `cycle15-standard-seed71-200y` | `Y0_s0`: `17.83/2.30 MiB (0.47s)` · `Y60_s240`: `31.20/4.22 MiB (1.00s)` · `Y100_s400`: `33.53/4.56 MiB (1.19s)` · `Y200_s800`: `34.64/4.80 MiB (1.49s)` |
| `cycle15-mortal-seed23-200y` | `Y0_s0`: `18.60/2.49 MiB (0.75s)` · `Y60_s240`: `33.34/4.79 MiB (1.53s)` · `Y100_s400`: `34.96/5.11 MiB (2.12s)` · `Y200_s800`: `37.30/5.43 MiB (1.96s)` |
| `cycle15-peaceful_dao-seed11-200y` | `Y0_s0`: `17.86/2.31 MiB (0.57s)` · `Y60_s240`: `30.78/4.17 MiB (0.92s)` · `Y100_s400`: `32.84/4.51 MiB (1.13s)` · `Y200_s800`: `32.78/4.63 MiB (1.28s)` |
| `cycle15-turbulent_jianghu-seed11-200y` | `Y0_s0`: `17.86/2.31 MiB (0.52s)` · `Y60_s240`: `31.86/4.28 MiB (0.84s)` · `Y100_s400`: `34.09/4.62 MiB (1.41s)` · `Y200_s800`: `36.16/4.95 MiB (1.63s)` |
| `cycle15-cataclysmic_chaos-seed11-200y` | `Y0_s0`: `17.86/2.31 MiB (0.60s)` · `Y60_s240`: `32.76/4.35 MiB (1.13s)` · `Y100_s400`: `35.06/4.67 MiB (1.50s)` · `Y200_s800`: `37.89/5.05 MiB (1.61s)` |
| `cycle15-peaceful_dao-seed23-200y` | `Y0_s0`: `17.83/2.31 MiB (0.55s)` · `Y60_s240`: `30.69/4.16 MiB (1.00s)` · `Y100_s400`: `32.62/4.48 MiB (0.98s)` · `Y200_s800`: `32.58/4.59 MiB (1.21s)` |
| `cycle15-turbulent_jianghu-seed23-200y` | `Y0_s0`: `17.83/2.31 MiB (0.48s)` · `Y60_s240`: `32.04/4.29 MiB (1.10s)` · `Y100_s400`: `34.20/4.60 MiB (1.17s)` · `Y200_s800`: `35.63/4.86 MiB (1.65s)` |
| `cycle15-cataclysmic_chaos-seed23-200y` | `Y0_s0`: `17.83/2.31 MiB (0.59s)` · `Y60_s240`: `32.64/4.34 MiB (1.22s)` · `Y100_s400`: `33.98/4.56 MiB (1.55s)` · `Y200_s800`: `37.72/5.05 MiB (1.60s)` |
| `cycle15-peaceful_dao-seed37-200y` | `Y0_s0`: `17.81/2.30 MiB (0.50s)` · `Y60_s240`: `30.59/4.15 MiB (0.81s)` · `Y100_s400`: `32.60/4.47 MiB (1.11s)` · `Y200_s800`: `32.79/4.62 MiB (1.17s)` |
| `cycle15-turbulent_jianghu-seed37-200y` | `Y0_s0`: `17.81/2.30 MiB (0.52s)` · `Y60_s240`: `31.94/4.29 MiB (1.08s)` · `Y100_s400`: `33.72/4.55 MiB (1.22s)` · `Y200_s800`: `35.30/4.84 MiB (1.48s)` |
| `cycle15-cataclysmic_chaos-seed37-200y` | `Y0_s0`: `17.81/2.30 MiB (0.58s)` · `Y60_s240`: `31.84/4.25 MiB (1.13s)` · `Y100_s400`: `34.15/4.56 MiB (1.51s)` · `Y200_s800`: `36.99/4.98 MiB (1.61s)` |
| `cycle15-peaceful_dao-seed71-200y` | `Y0_s0`: `17.83/2.30 MiB (0.48s)` · `Y60_s240`: `30.67/4.15 MiB (0.79s)` · `Y100_s400`: `32.56/4.47 MiB (1.23s)` · `Y200_s800`: `33.09/4.65 MiB (1.09s)` |
| `cycle15-turbulent_jianghu-seed71-200y` | `Y0_s0`: `17.83/2.30 MiB (0.48s)` · `Y60_s240`: `32.37/4.34 MiB (1.00s)` · `Y100_s400`: `33.89/4.60 MiB (1.29s)` · `Y200_s800`: `35.05/4.80 MiB (1.39s)` |
| `cycle15-cataclysmic_chaos-seed71-200y` | `Y0_s0`: `17.83/2.30 MiB (0.61s)` · `Y60_s240`: `33.06/4.39 MiB (0.96s)` · `Y100_s400`: `34.85/4.65 MiB (1.57s)` · `Y200_s800`: `37.36/5.00 MiB (1.24s)` |

- Note: Checkpoints with `load_s > 2.0s`: `[('cycle15-standard-seed23-400y', 'Y400_s1600', 2.105), ('cycle15-mortal-seed23-200y', 'Y100_s400', 2.119)]` (save-size budget `<= 45.0 MiB` passes **`89/89`**; max **`38.43 MiB`** at `cycle15-standard-seed23-400y:Y400_s1600`).

## 5. All Three `AC-OG-30` Full-50y Auto-Pause Bands (incl. `[2, 10]` Chaos Rule)

| Run | Preset | `0`-watched (in/tot · mean · band · windows) | `4`-watched (in/tot · mean · band · windows) | `16`-watched (in/tot · mean · band · windows · refills) |
|---|---|---|---|---|
| `cycle15-standard-seed11-200y` | `standard` | `4/4` · `5.25` · `[2, 8]` (Y1200_1250:4, Y1250_1300:5, Y1300_1350:5, Y1350_1400:7) | `4/4` · `10.0` · `[7, 14]` (Y1200_1250:8, Y1250_1300:11, Y1300_1350:10, Y1350_1400:11) | `4/4` · `22.0` · `[12, 28]` (Y1200_1250:19, Y1250_1300:22, Y1300_1350:23, Y1350_1400:24; refills=`46`) |
| `cycle15-standard-seed11-400y` | `standard` | `8/8` · `4.88` · `[2, 8]` (Y1200_1250:4, Y1250_1300:5, Y1300_1350:5, Y1350_1400:7, Y1400_1450:4, Y1450_1500:5, Y1500_1550:5, Y1550_1600:4) | `8/8` · `10.0` · `[7, 14]` (Y1200_1250:8, Y1250_1300:11, Y1300_1350:10, Y1350_1400:11, Y1400_1450:8, Y1450_1500:11, Y1500_1550:10, Y1550_1600:10, Y1600_1650:1) | `8/8` · `20.38` · `[12, 28]` (Y1200_1250:19, Y1250_1300:22, Y1300_1350:23, Y1350_1400:24, Y1400_1450:22, Y1450_1500:18, Y1500_1550:20, Y1550_1600:15; refills=`65`) |
| `cycle15-standard-seed23-200y` | `standard` | `4/4` · `5.25` · `[2, 8]` (Y1200_1250:5, Y1250_1300:6, Y1300_1350:5, Y1350_1400:5) | `4/4` · `10.0` · `[7, 14]` (Y1200_1250:10, Y1250_1300:9, Y1300_1350:10, Y1350_1400:11) | `4/4` · `21.0` · `[12, 28]` (Y1200_1250:20, Y1250_1300:23, Y1300_1350:23, Y1350_1400:18; refills=`45`) |
| `cycle15-standard-seed23-400y` | `standard` | `8/8` · `5.25` · `[2, 8]` (Y1200_1250:5, Y1250_1300:6, Y1300_1350:5, Y1350_1400:6, Y1400_1450:5, Y1450_1500:5, Y1500_1550:6, Y1550_1600:4) | `8/8` · `8.63` · `[7, 14]` (Y1200_1250:10, Y1250_1300:9, Y1300_1350:9, Y1350_1400:9, Y1400_1450:8, Y1450_1500:9, Y1500_1550:8, Y1550_1600:7) | `8/8` · `19.75` · `[12, 28]` (Y1200_1250:20, Y1250_1300:23, Y1300_1350:24, Y1350_1400:18, Y1400_1450:18, Y1450_1500:20, Y1500_1550:20, Y1550_1600:14, Y1600_1650:1; refills=`64`) |
| `cycle15-standard-seed37-200y` | `standard` | `4/4` · `4.75` · `[2, 8]` (Y1200_1250:4, Y1250_1300:7, Y1300_1350:5, Y1350_1400:3) | `3/4` · `8.5` · `[7, 14]` (Y1200_1250:6, Y1250_1300:11, Y1300_1350:7, Y1350_1400:10) | `4/4` · `20.0` · `[12, 28]` (Y1200_1250:19, Y1250_1300:21, Y1300_1350:20, Y1350_1400:20; refills=`50`) |
| `cycle15-standard-seed41-200y` | `standard` | `4/4` · `5.25` · `[2, 8]` (Y1200_1250:3, Y1250_1300:7, Y1300_1350:5, Y1350_1400:6) | `4/4` · `9.25` · `[7, 14]` (Y1200_1250:7, Y1250_1300:9, Y1300_1350:10, Y1350_1400:11) | `4/4` · `20.25` · `[12, 28]` (Y1200_1250:20, Y1250_1300:19, Y1300_1350:22, Y1350_1400:20; refills=`57`) |
| `cycle15-standard-seed53-200y` | `standard` | `4/4` · `4.5` · `[2, 8]` (Y1200_1250:5, Y1250_1300:3, Y1300_1350:5, Y1350_1400:5) | `4/4` · `9.0` · `[7, 14]` (Y1200_1250:10, Y1250_1300:7, Y1300_1350:10, Y1350_1400:9) | `4/4` · `21.75` · `[12, 28]` (Y1200_1250:24, Y1250_1300:20, Y1300_1350:23, Y1350_1400:20; refills=`42`) |
| `cycle15-standard-seed71-200y` | `standard` | `4/4` · `6.25` · `[2, 8]` (Y1200_1250:6, Y1250_1300:5, Y1300_1350:7, Y1350_1400:7) | `4/4` · `9.75` · `[7, 14]` (Y1200_1250:8, Y1250_1300:9, Y1300_1350:10, Y1350_1400:12) | `4/4` · `22.5` · `[12, 28]` (Y1200_1250:21, Y1250_1300:22, Y1300_1350:23, Y1350_1400:24; refills=`51`) |
| `cycle15-mortal-seed23-200y` | `standard` | `4/4` · `4.0` · `[2, 8]` (Y1200_1250:5, Y1250_1300:3, Y1300_1350:3, Y1350_1400:4, Y1400_1450:1) | `4/4` · `10.0` · `[7, 14]` (Y1200_1250:8, Y1250_1300:8, Y1300_1350:10, Y1350_1400:11, Y1400_1450:3) | `4/4` · `23.25` · `[12, 28]` (Y1200_1250:19, Y1250_1300:23, Y1300_1350:20, Y1350_1400:19, Y1400_1450:12; refills=`61`) |
| `cycle15-peaceful_dao-seed11-200y` | `peaceful_dao` | `4/4` · `3.25` · `[2, 8]` (Y1200_1250:3, Y1250_1300:3, Y1300_1350:5, Y1350_1400:2) | `4/4` · `8.5` · `[7, 14]` (Y1200_1250:9, Y1250_1300:9, Y1300_1350:8, Y1350_1400:8) | `4/4` · `19.75` · `[12, 28]` (Y1200_1250:20, Y1250_1300:17, Y1300_1350:24, Y1350_1400:18; refills=`46`) |
| `cycle15-turbulent_jianghu-seed11-200y` | `turbulent_jianghu` | `4/4` · `6.25` · `[2, 10]` (Y1200_1250:5, Y1250_1300:6, Y1300_1350:7, Y1350_1400:7) | `4/4` · `10.75` · `[7, 14]` (Y1200_1250:9, Y1250_1300:11, Y1300_1350:11, Y1350_1400:12) | `4/4` · `23.0` · `[12, 28]` (Y1200_1250:24, Y1250_1300:21, Y1300_1350:24, Y1350_1400:22, Y1400_1450:1; refills=`57`) |
| `cycle15-cataclysmic_chaos-seed11-200y` | `cataclysmic_chaos` | `4/4` · `6.75` · `[2, 10]` (Y1200_1250:5, Y1250_1300:8, Y1300_1350:6, Y1350_1400:8) | `4/4` · `10.75` · `[7, 14]` (Y1200_1250:9, Y1250_1300:13, Y1300_1350:11, Y1350_1400:10) | `4/4` · `23.5` · `[12, 28]` (Y1200_1250:25, Y1250_1300:25, Y1300_1350:22, Y1350_1400:22; refills=`59`) |
| `cycle15-peaceful_dao-seed23-200y` | `peaceful_dao` | `4/4` · `3.25` · `[2, 8]` (Y1200_1250:4, Y1250_1300:2, Y1300_1350:4, Y1350_1400:3) | `4/4` · `9.0` · `[7, 14]` (Y1200_1250:9, Y1250_1300:8, Y1300_1350:10, Y1350_1400:9) | `4/4` · `20.5` · `[12, 28]` (Y1200_1250:20, Y1250_1300:22, Y1300_1350:21, Y1350_1400:19; refills=`44`) |
| `cycle15-turbulent_jianghu-seed23-200y` | `turbulent_jianghu` | `4/4` · `5.5` · `[2, 10]` (Y1200_1250:5, Y1250_1300:6, Y1300_1350:6, Y1350_1400:5) | `4/4` · `10.0` · `[7, 14]` (Y1200_1250:10, Y1250_1300:11, Y1300_1350:9, Y1350_1400:10) | `4/4` · `22.0` · `[12, 28]` (Y1200_1250:20, Y1250_1300:25, Y1300_1350:23, Y1350_1400:20; refills=`43`) |
| `cycle15-cataclysmic_chaos-seed23-200y` | `cataclysmic_chaos` | `4/4` · `6.0` · `[2, 10]` (Y1200_1250:6, Y1250_1300:5, Y1300_1350:7, Y1350_1400:5, Y1400_1450:1) | `4/4` · `10.75` · `[7, 14]` (Y1200_1250:11, Y1250_1300:12, Y1300_1350:10, Y1350_1400:10) | `4/4` · `23.5` · `[12, 28]` (Y1200_1250:24, Y1250_1300:25, Y1300_1350:23, Y1350_1400:22; refills=`41`) |
| `cycle15-peaceful_dao-seed37-200y` | `peaceful_dao` | `4/4` · `4.0` · `[2, 8]` (Y1200_1250:3, Y1250_1300:5, Y1300_1350:4, Y1350_1400:3, Y1400_1450:1) | `4/4` · `9.25` · `[7, 14]` (Y1200_1250:8, Y1250_1300:10, Y1300_1350:10, Y1350_1400:8, Y1400_1450:1) | `4/4` · `21.0` · `[12, 28]` (Y1200_1250:22, Y1250_1300:20, Y1300_1350:21, Y1350_1400:20, Y1400_1450:1; refills=`52`) |
| `cycle15-turbulent_jianghu-seed37-200y` | `turbulent_jianghu` | `4/4` · `5.5` · `[2, 10]` (Y1200_1250:5, Y1250_1300:5, Y1300_1350:7, Y1350_1400:5) | `4/4` · `9.75` · `[7, 14]` (Y1200_1250:9, Y1250_1300:9, Y1300_1350:11, Y1350_1400:9, Y1400_1450:1) | `4/4` · `21.0` · `[12, 28]` (Y1200_1250:21, Y1250_1300:23, Y1300_1350:21, Y1350_1400:18, Y1400_1450:1; refills=`56`) |
| `cycle15-cataclysmic_chaos-seed37-200y` | `cataclysmic_chaos` | `4/4` · `7.0` · `[2, 10]` (Y1200_1250:6, Y1250_1300:8, Y1300_1350:7, Y1350_1400:7) | `4/4` · `10.25` · `[7, 14]` (Y1200_1250:9, Y1250_1300:12, Y1300_1350:9, Y1350_1400:11) | `4/4` · `23.25` · `[12, 28]` (Y1200_1250:22, Y1250_1300:24, Y1300_1350:27, Y1350_1400:20; refills=`57`) |
| `cycle15-peaceful_dao-seed71-200y` | `peaceful_dao` | `3/4` · `3.25` · `[2, 8]` (Y1200_1250:5, Y1250_1300:4, Y1300_1350:3, Y1350_1400:1) | `3/4` · `7.5` · `[7, 14]` (Y1200_1250:9, Y1250_1300:6, Y1300_1350:7, Y1350_1400:8) | `4/4` · `20.25` · `[12, 28]` (Y1200_1250:18, Y1250_1300:22, Y1300_1350:22, Y1350_1400:19; refills=`41`) |
| `cycle15-turbulent_jianghu-seed71-200y` | `turbulent_jianghu` | `4/4` · `7.25` · `[2, 10]` (Y1200_1250:8, Y1250_1300:7, Y1300_1350:7, Y1350_1400:7) | `4/4` · `11.0` · `[7, 14]` (Y1200_1250:11, Y1250_1300:12, Y1300_1350:11, Y1350_1400:10) | `4/4` · `23.25` · `[12, 28]` (Y1200_1250:23, Y1250_1300:27, Y1300_1350:22, Y1350_1400:21; refills=`54`) |
| `cycle15-cataclysmic_chaos-seed71-200y` | `cataclysmic_chaos` | `4/4` · `6.25` · `[2, 10]` (Y1200_1250:6, Y1250_1300:6, Y1300_1350:7, Y1350_1400:6) | `4/4` · `12.0` · `[7, 14]` (Y1200_1250:13, Y1250_1300:12, Y1300_1350:12, Y1350_1400:11) | `4/4` · `24.0` · `[12, 28]` (Y1200_1250:26, Y1250_1300:25, Y1300_1350:23, Y1350_1400:22; refills=`64`) |

- OOB runs: `0`-w `['cycle15-peaceful_dao-seed71-200y']` · `4`-w `['cycle15-standard-seed37-200y', 'cycle15-peaceful_dao-seed71-200y']` · `16`-w `[]`

## 6. 4-Seed Preset Authority Matrix (`Kendall τ`, `16` Series)

| Seed | Metric | `[peaceful_dao, standard, turbulent_jianghu, cataclysmic_chaos]` | `τ` |
|---:|---|---|---:|
| `11` | `wars` (`wars_declared_total`) | `[2, 59, 152, 222]` | **`1.000`** |
| `11` | `shatters` (`organic_sect_shatters`) | `[0, 11, 18, 29]` | **`1.000`** |
| `11` | `schisms` (`organic_sect_schisms`) | `[4, 9, 15, 25]` | **`1.000`** |
| `11` | `ruins_perm` (`permanent_ruins_formed_total`) | `[5, 48, 96, 148]` | **`1.000`** |
| `23` | `wars` (`wars_declared_total`) | `[0, 77, 174, 134]` | **`0.667`** |
| `23` | `shatters` (`organic_sect_shatters`) | `[0, 11, 19, 22]` | **`1.000`** |
| `23` | `schisms` (`organic_sect_schisms`) | `[3, 9, 15, 20]` | **`1.000`** |
| `23` | `ruins_perm` (`permanent_ruins_formed_total`) | `[4, 63, 104, 116]` | **`1.000`** |
| `37` | `wars` (`wars_declared_total`) | `[0, 32, 135, 160]` | **`1.000`** |
| `37` | `shatters` (`organic_sect_shatters`) | `[0, 5, 16, 25]` | **`1.000`** |
| `37` | `schisms` (`organic_sect_schisms`) | `[5, 7, 16, 21]` | **`1.000`** |
| `37` | `ruins_perm` (`permanent_ruins_formed_total`) | `[3, 25, 105, 91]` | **`0.667`** |
| `71` | `wars` (`wars_declared_total`) | `[1, 70, 145, 218]` | **`1.000`** |
| `71` | `shatters` (`organic_sect_shatters`) | `[0, 9, 20, 25]` | **`1.000`** |
| `71` | `schisms` (`organic_sect_schisms`) | `[2, 8, 17, 18]` | **`1.000`** |
| `71` | `ruins_perm` (`permanent_ruins_formed_total`) | `[5, 47, 88, 133]` | **`1.000`** |

- Perfect `τ = 1.000`: **`14/16`**

## 7. 4-Way Parallel `--god-rollback-soak` (`cycle15-god-rollback-soak.json`)

- **Overall `all_ok`:** **`True`** · **`max_money_gap_abs`:** **`1.377e-07`** · **`max_orphaned_ripples`:** **`0`** · **`wall_s`:** `1164.09`
- **`early_s11`:** `all_ok=True`, `decrees=25/25`, `seeds=10/10`, `apply_ok=35/35`, `created_normal_path=35/35`, `rb_hash=35/35`, `rep_hash=35/35`, `batch_ok=True`, `evict_ok=True`, `max_gap=8.495e-08`, `orphans=0`, `wall_s=631.1800000000001`
- **`early_s23`:** `all_ok=True`, `decrees=25/25`, `seeds=10/10`, `apply_ok=35/35`, `created_normal_path=35/35`, `rb_hash=35/35`, `rep_hash=35/35`, `batch_ok=True`, `evict_ok=True`, `max_gap=6.438e-08`, `orphans=0`, `wall_s=631.09`
- **`early_s37`:** `all_ok=True`, `decrees=25/25`, `seeds=10/10`, `apply_ok=35/35`, `created_normal_path=35/35`, `rb_hash=35/35`, `rep_hash=35/35`, `batch_ok=True`, `evict_ok=True`, `max_gap=7.250e-08`, `orphans=0`, `wall_s=634.17`
- **`late_y1380_s11`:** `all_ok=True`, `decrees=25/25`, `seeds=10/10`, `apply_ok=35/35`, `created_normal_path=35/35`, `rb_hash=35/35`, `rep_hash=35/35`, `batch_ok=True`, `evict_ok=True`, `max_gap=1.377e-07`, `orphans=0`, `wall_s=1144.55`

## 8. Headless UI Crawl (`ui-crawl-cycle15-grand-sim-2026-12-23.json`)

- **`screens_visited`:** `1103` · **`bare_vi_in_en_count`:** **`0`** · **`bare_en_in_vi_count`:** **`0`** (fixed from Cycle 14's `41`!) · **`annotated_vi_in_en_count`:** `511` · **`text_findings_count`:** **`0`** · **`layout_findings_count`:** **`0`** · **`runtime_findings_count`:** **`0`** · **`orphan_delta`:** **`0`** · **`truncated_label_count`:** **`1431`**
- Note: First crawl attempt hit the default `300000ms` watchdog at `grand_sim_v2_p4_en_PSEUDO/1920x1080/character_finder` under concurrent CPU load; rerun with `--budget-ms 600000` exited `0` in `283.64s` (`wall_ms=264807`, `NUL_STDERR=0`).

## 9. FULL GdUnit4 Test Suite (`--all --jobs 8`)

- `== PASS: 4136 cases across 476 units in 102 buckets (jobs=8) | wall 779.1s | serial-sum 5879.8s | speedup 7.55x | slowest B09 259.7s (tests/unit/build/build_generator_allocator_and_config_test.gd (+22 more)) ==`
- `EXIT_GDUNIT4=0`
- `WALL_S=779.75`
- Verified `0` failures, `0` errors, `0` crashes, `0` orphan warnings across `102/102` buckets (`4,136` cases across `476` units).

## 10. Live Vulkan Forward+ Screenshots (`29/30` Fresh; `p4-06` Stale Due to Deterministic Engine/Guard Crash)

- **`p3-en-1080`, `p3-vi-720`, `p3-en-720`, `p3-vi-1080`, `p4-en-1080`, `p4-vi-1080`:** ALL `rc=0` (`28/30` PNGs fresh on first pass; `p4-02-live-dramas-and-popover-vi-720p.png` refreshed on both initial run and solo retry = **`29/30` fresh**).
- **Crash in `p4-vi-720` (reproduced twice deterministically, `rc=3221225501` / `0xC000001D` signal 4):**
  - `ERROR: FATAL: Condition "!e" is true. at: operator[] (./core/templates/rb_map.h:710)`
  - Backtrace: `res://src/ui/input/input_guards.gd:55` (`is_ime_composing` -> `DisplayServer.ime_get_text()`) <- `input_guards.gd:68` (`is_text_input_active`) <- `res://src/ui/tooltip/tooltip_layer.gd:366` (`_input`).
  - Impact: `p4-06-character-finder-compact-vi-720p.png` was **NOT** refreshed on Cycle 15 (remains stale Cycle 14 bytes on disk; noted honestly in manifest).
- **Direct visual inspection (`read_file`, high resolution, 7 key changed PNGs):**
  1. `p4-03-titans-relics-en-1080p.png`: Crisp `Titans & Relics` lens (`HT`, `NA`, `Relic`, `Relic Lure`, `+N = clustered`), clear cluster badges, EN `17.8k SS  7 auc`, `+3 ripples` coalescing below uncoalesced `Drop Relic Lure`/`Bless Bloodline` cards, clean 4-card Spotlight strip (minor: parenthetical VI relic names truncate with `...`).
  2. `p4-04-legacy-ruins-vi-1080p.png`: Crisp VI `Di Tích & Đạo Thống` lens, zero overlapping cluster badges, `17.8k LT  7 đấu giá`, `+3 dư chấn` coalesced cards, clean VI `Tiêu Điểm` strip.
  3. `p4-08-character-biography-v2-vi-1080p.png`: Header vs Lineage Tree portrait parity 1:1 (`Châu Phi Vân`), clean VI dates (`N1214 Xuân`, `N1205 Hạ`), 3-gen tree with solid bloodline / dashed master-disciple edges and `+1`/`+3` pills, zero clipping.
  4. `p4-12-watched-follow-loop-y1380-en-1080p.png`: `Y1380` `Châu Tiểu Đàm` (`Watch 3`, `Deity Transformation · Peak`, `Rating 159,419`), readable `MEMORIES TIMELINE (16/16)`, `24.3k SS  9 auc`, crisp `Demon Tide` pill and `Ratings as of Y1379 · Spring`.
  5. `p4-12b-observer-spotlight-strip-y1380-en-1080p.png`: `Y1380` `Sect Realms`, `Watch 4` Spotlight strip with distinct 3rd-line activities, all 9 sect labels legible with golden watched traveler route line across north.
  6. `p4-14-observer-new-game-preset-en-1080p.png`: Clean `New Game` modal (`Observer (Thiên Đạo)` selected, `Turbulent Jianghu` dropdown, 4-card preset grid with War/Calamities/Era labels, seed box, `Begin Observing World` CTA, `v1.0.0` footer).
  7. `p4-16-lineage-tree-parent-master-en-1080p.png`: Header vs Lineage Tree portrait parity 1:1 (`Tuyển Hạc`), crisp 4-gen bloodline + master-disciple graph with clear solid/dashed key and zero overlap.

## 11. Windows `[preset.1]` Release Export & `release_template` Smoke

- **Stock `[preset.1]` export (`cycle15-export-verify.json`):** `ok=True`, `failures=0`, `files=18031`, `total=2.65 GiB (2709.40 MiB, 2,841,010,530 B)`, `export_wall_s=94.33s`, **`stock_exit=1`** (`AppBootstrap: profiler script res://tools/perf/world_ticker_profiler.gd is not packaged in this export`)
- **Temporary `[preset.2]` `SmokeProbe` `release_template` smoke (`cycle15-export-smoke.log`):**
  - `mem_y1201`: **`1083.02 MB`** (Cycle 14: `1374.09 MB`, **`-291.07 MB`**)
  - `early ratings=on`: `5.22 seasons/s | S8.3=27.66ms (p99=55.44ms) | tick=153.6ms (p99=198.2ms)`
  - `early ratings=off`: `6.12 seasons/s | S8.3=25.21ms (p99=45.89ms) | tick=158.8ms (p99=244.4ms)` (Cycle 14: `tick p99=269.6ms`)
  - **CRASH:** `SMOKE_EXIT=3221225477` (`0xC0000005` access violation) at `90.54s` (`SMOKE_STDERR_BYTES=0`), Windows Event Log `Event ID 1000`: `Faulting application name: TenThousandDaosSmoke.exe`, `Faulting module name: msvcrt.dll`, `Fault offset: 0x000000000007b7c0`, `Report Id: 973e7b8b-f363-4988-a36e-42c43d810642`. `cycle15-release-smoke.json` was **not written**.
  - Hygiene: `CFG_RESTORED=True`, `CFG_DIFF_EMPTY=True`, `TEMP_DIR_EXISTS=False`, `POST_PROCS=0`.

## 12. Honest Summary of All `FAIL` & `CONCERNS` Rows

### `FAIL` Rows
1. **4-Seed Preset Authority (`Kendall τ = 14/16`):** Non-monotonic inversions on `seed 23` `wars` (`[0, 77, 174, 134]`, `τ=0.667`) and `seed 37` `ruins_perm` (`[3, 25, 105, 91]`, `τ=0.667`).
2. **Save/Reload Bit-Identity (`82/84` `lvr`, `84/84` `r2r`):** `20/20` observer runs passed `4/4`, **but** `cycle15-mortal-seed23-200y` failed `lvr` on 2 splits (`s=412->428` and `s=784->800`, both `session_meta` only; details: `[{'run': 'cycle15-mortal-seed23-200y', 'split_season': 412, 'end_season': 428, 'lvr': False, 'r2r': True, 's1_div': [], 'end_div': ['session_meta']}, {'run': 'cycle15-mortal-seed23-200y', 'split_season': 784, 'end_season': 800, 'lvr': False, 'r2r': True, 's1_div': ['session_meta'], 'end_div': ['session_meta']}]`).
3. **Cataclysmic Hegemony Ratio Cap (`cat max ratio = 7.06 > 4.5`):** `cycle15-cataclysmic_chaos-seed71-200y` ended at `hegemony_ratio=7.06` (`std 6/6` passed `ht_turn>=2` and `heg>=1`).
4. **Live Vulkan Screenshots (`29/30` fresh):** `p4-vi-720` crashed deterministically twice (`rc=3221225501`, `signal 4` in `src/ui/input/input_guards.gd:55` `DisplayServer.ime_get_text()` via `tooltip_layer.gd:366`), leaving `p4-06-character-finder-compact-vi-720p.png` stale from Cycle 14.
5. **Release-Template Smoke (`SMOKE_EXIT=3221225477`):** `TenThousandDaosSmoke.exe` crashed with `0xC0000005` in `msvcrt.dll+0x7b7c0` after `early ratings=off` (`90.54s`), so `AC-OG-25`, `Y1400` load/RSS, late `Y1380` perf, and `cycle15-release-smoke.json` were not produced.

### `CONCERNS` Rows
6. **Skipped 22nd soak (`mortal-seed11-200y`):** Skipped per user operational update after `3600s` timeout under 8-way contention; `21/22` soak matrix completed (`4a`, `4c`, `4f`, `4j`, `4l` marked `CONCERNS` solely for `21/22` coverage where metrics otherwise passed).
7. **UI Crawl `truncated_label_count=1431`:** `bare_vi_in_en=0`, `bare_en_in_vi=0`, `text_findings=0`, `layout=0`, `runtime=0`, `orphan_delta=0`, **but** `1431` truncated labels remain (plus `annotated_vi_in_en=511`).
8. **8-Column Bio Rel (`dup=1`, `mdk=1`):** Total violations `2` across `33,199` bios (`ov=0, dup=1, sd=0, swd=0, swsp=0, rem=0, swk=0, mdk=1` — down from C14 `mdk=9`).
9. **`AC-OG-30` bands:** `0`-w **`20/21`** (`OOB=['cycle15-peaceful_dao-seed71-200y']`), `4`-w **`19/21`** (`OOB=['cycle15-standard-seed37-200y', 'cycle15-peaceful_dao-seed71-200y']`), `16`-w **`21/21`** (`OOB=[]`).
*(Informational: `4i` prose & ledger is `PASS` with `lint=0`, `bio_vi=0`, `sem=0`, `shat_t6=0`, `dup_ruin=0`, and `verbatim_bio_body_reuse=33` down from C14 `79`.)*

## 13. Hygiene & Clean-Checkout Notes

- Every text file in `production/qa/evidence/grand-sim-v2/cycle15-reports/` and `cycle15-verification-manifest.json` was normalized to **pure UTF-8 LF (`\n`, zero `\r` bytes)** BEFORE SHA-256 hashing.
- `export_presets.cfg` restored byte-for-byte (`CFG_DIFF_EMPTY=True`); temp export directory deleted (`TEMP_DIRS_LEFT=0`); `default_bus_layout.tres` restored clean.
- Note: 4 untracked Godot `.uid` sidecar files under `tests/unit/` were generated by Godot during Gate 2 (`test_cycle15_*.gd.uid`); left untouched per exclusive writable path rules (`production/qa/**`).
