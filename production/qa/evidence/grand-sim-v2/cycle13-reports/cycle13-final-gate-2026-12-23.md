# Cycle 13 (Wave 13B) Consolidated Final Verification Gate Report — Living World Grand-Sim v2 (2026-12-23)

- **Date:** 2026-12-23
- **Branch:** `t3/living-world-grand-sim-depth`
- **`CODE_HEAD` (`git_head`):** `c3e0d2f9576211e00ae60217282f9b1cad0df88b`
- **`CODE_TREE` (`git_write_tree`):** `591a8fdf327ab1d764194b9cc76fa944e5a7e446` (mismatches across `23/23` JSON artifacts: **`0`**)
- **Overall Mechanical Verdict:** **`FAIL`** *(PASS=9, CONCERNS=7, FAIL=3; ANY `CONCERNS` or `FAIL` prevents `PASS`; zero relabelling.)*
- **Tracked Clean-Checkout Reports Dir:** `production/qa/evidence/grand-sim-v2/cycle13-reports/`
- **Tracked SHA-256 Manifest:** `production/qa/evidence/grand-sim-v2/cycle13-verification-manifest.json`
- **Native Cores (gitignored per `ADR-0015`):**
  - `world_core.windows.template_debug.x86_64.dll`: `4,209,664 B` · SHA-256 `BE5CDC0F8CD35319C190F8B68D5671B8F5C6B638048269155A4A52E89825F3DF`
  - `world_core.windows.template_release.x86_64.dll`: `4,024,320 B` · SHA-256 `036BE85491ABC1E12608DAD40CF12003EF773C522D49B06AD6371CF707880E84`
  - `fight_core.windows.template_debug.x86_64.dll`: `2,471,424 B` · SHA-256 `3C7B5AA09DB80467C540237D68224E5187C0483B36E6D5EEC42BD672F7A6CE72`
  - `fight_core.windows.template_release.x86_64.dll`: `2,217,984 B` · SHA-256 `BBCB5C89FC92033E0B5880F0E3E5B351D3C814C19026CF6B6A361E203746B681`

## 1. Mechanical Gate Summary Table

| # | Gate | Target | Cycle 13 Result | Verdict |
|---|---|---|---|---|
| 0 | **Same-Tree Guarantee** | `0` `git_head`/`git_write_tree`/`git_branch` mismatches | `0` mismatches across `23/23` JSON artifacts (`c3e0d2f9` / `591a8fdf` / `t3/living-world-grand-sim-depth`) | **PASS** |
| 1 | **`check.py` (18/18) & CI Gate Trio** | `0/0/0/0` (`check.py`, `run_l10n_ci`, `prose_tokens`, `registry.sh`) | `SUMMARY: CHECK=0 L10N=0 PROSE=0 REGISTRY=0 WALL_S=54.89` — `check: 18 passed, 0 failed, 0 skipped in 30.5 s` · `L10N LAUNCH CI GATE PASS: C_ui(vi/en)=1.0000/1.0000 (5031 keys) | C_data_P0(vi/en)=1.0000/1.0000 (13603 recs) | C_data_P1(vi/en)=1.0000/1.0000 (7091 recs) | K_collision=0 | world_history_bare_hv=0/1011 | data_bin_l10n_bytes=0 | preset1_ok=True | G_tofu=0 H_ratio=[1.4375,1.5000] bbox_clips=0 | violations=0` · `PASS: 0 violations across 4 JSON file(s) (108 prose fields), 36 locale sidecar desc checks, and 1179 GDScript string literals in src/gameplay/session/query_talismans.gd.` | **PASS** |
| 2 | **43-Suite GdUnit4 Sweep (`--jobs 6`)** | `43/43` PASS | `== FAIL: 497 cases across 43 units in 6 buckets (jobs=6) | wall 251.9s | serial-sum 944.3s | speedup 3.75x | slowest B03 251.9s (tests/unit/narrative/narrative_chronicle_and_wiki_test.gd (+12 more)) | 1/6 buckets failed (0 err, 2 fail) ==` (`EXIT_GDUNIT4=1`); 1 deterministic failure reproduced in isolate (`== FAIL: 4 cases across 1 units in 1 buckets (jobs=1) | wall 13.6s | serial-sum 13.5s | speedup 1.00x | slowest B01 13.5s (tests/unit/world/test_cycle4_cast_and_sim.gd) | 1/1 buckets failed (0 err, 2 fail) ==`): `tests/unit/world/test_cycle4_cast_and_sim.gd:446/452` (`0` err, `2` fail; all 3 Cycle 12 failures now PASS) | **FAIL** |
| 3 | **Headless UI Crawl (`crawl_ui.gd`)** | `bare_vi=0, trunc=0, layout=0, runtime=0, orphan=0` | `1103` screens, **`bare_vi_in_en=0`** (C12: `264`), `annotated_vi_in_en=511`, `truncated_label_count=1425`, **`layout=0`** (C12: `18`), `runtime=0`, `text=0`, `orphan_delta=0` | **CONCERNS** |
| 4a | **Phase 2 Macro & `era2_distinct_count`** | `20/20` P2; `era2_distinct_count >= 3` | **`20/20`** `P2=T`; std 6-seed **`era2_distinct_count = 4`** (demon_tide, immortal_ascendance, waning_qi, warring_sects) | **PASS** |
| 4b | **4-Seed Preset Authority (`Kendall τ`)** | `τ = 1.000` on `16/16` series (`11,23,37,71`) | **`15/16`** series `τ = 1.000` (`s=11 ruins=[6, 42, 128, 128]`, **`τ = 0.833`** tied at 128 cap) | **CONCERNS** |
| 4c | **KD Equilibrium (End & All-Checkpoint)** | End & ALL checkpoints in `[198,242]` | End: **`20/20`**; All-checkpoint: **`20/20`** (`141/141` checkpoints) | **PASS** |
| 4d | **Save/Reload Bit-Identity (`4 x 20 = 80`)** | `80/80` `lvr` · `80/80` `r2r` | **`78/80` `lvr` · `80/80` `r2r`** (`cycle13-mortal-seed11-200y` failed `lvr` at `s=500` and `s=784`, both `r2r=True`) | **FAIL** |
| 4e | **7-Column Bio Relationship Integrity** | `0x7` across all bios (`ov/dup/sd/swd/swsp/rem/swk`) | `31,362` bios: `ov=0, dup=0, sd=2, swd=0, swsp=0, rem=0, swk=4` (C12: `swd=2, swk=103`) | **CONCERNS** |
| 4f | **`AC-NA-19` Distinct Milestone Kinds** | `p50 >= 6` on `20/20` runs | **`20/20`** PASS (`p50`: `8.0-8.0`, `mean`: `6.38-7.49`; C12: `4/20`) | **PASS** |
| 4g | **Watched Gap (`<=25y`) & 3 `AC-OG-30` Bands** | `20/20` `wmax<=25y`; `0`/`4 [7,14]`/`16 [12,28]` | `wmax<=25y`: **`20/20`** (max `21.00y` mortal, `13.25y` obs); `0`-w `[2,8]`: **`19/20`**; `4`-w `[7,14]`: **`16/20`** (C12: `12/20`); `16`-w `[12,28]`: **`20/20`** (`84/84`) | **CONCERNS** |
| 4h | **HT Turnover, Hegemon & Cataclysmic Cap** | Std 6: `ht_turn>=2`, `heg>=1`; cat `ratio<=4.5` | Std `ht_turn>=2`: **`6/6`**; Std `heg>=1`: **`6/6`**; cat max ratio: **`2.60`** | **PASS** |
| 4i | **Prose Lints, `bio_vi` & Top-50 Semantic Audit** | `lint=0`, `bio_vi=0`, `sem=0`, `shat_t6=0`, `dup_ruin=0` | `lint=0`, **`bio_vi=0`** (C12: `1`), **`sem=1`** (`cataclysmic_chaos-seed37`: `technique_not_forged` `e8709`), `shat_t6=0`, `dup_ruin=0` (`verbatim_bio_body_reuse=95` tracked separately) | **CONCERNS** |
| 4j | **Save-Size Budget (`<= 45.0 MiB` UTF-8, incl. `Y1600`)** | All checkpoints `<= 45.0 MiB` | `20/20` runs `<= 45.0 MiB`; max **`44.48 MiB`** (`Y1600`: `44.48 MiB`, headroom `0.52 MiB`) | **PASS** |
| 4k | **4-Way Parallel `--god-rollback-soak`** | `4/4` sweeps `all_ok=True`, `orphans=0`, `gap<=1e-5` | `all_ok=False` (`3/4` sweeps True; `early_s11/s23/s37` PASS, `late_y1380_s11` FAIL with 2 `dao_lineage_cap_exceeded`: `bless_bloodline`, `rise_of_new_dynasty` + `batch_ok=False`; `reported_max=9.81e-08`, `scanned_entry_max=1.26e-07`, `orphans=0`, `evict=4/4 True`) | **FAIL** |
| 4l | **Mortal Mode Succession (`mortal-seed11-200y`)** | `mortal_successions >= 1` | **`mortal_successions = 3`** (`played=800`, `post_death=0`, `heirs=3`, `adopted=4`, `bt=0/12`, `dao_lu=0`, `refused=0/4`; C12: `0`) | **PASS** |
| 5 | **30 Live Vulkan Forward+ PNGs** | `30/30` fresh, `stale=0`, `occ=0`, `vi_leaks=0` | `PNG_COUNT=30 STALE_COUNT=0 BAD_RUNS=0 TOTAL_WALL_S=355.89 STALE=[]`, `vi_realm_lineage_leaks=0` (p3), EN Spotlight cards show English realms, `p4-12b` **`occluded_sect_labels=1 (buildings=1 routes=0)`** (C12: `3 routes=3`); duplicate Spotlight subtitle nit in `p3-06/08/09`, `p4-01/03/11/11b/15/15b` | **CONCERNS** |
| 6a | **`[preset.1]` Windows Release Export & PCK Audit** | `ok=true`, `failures=0`, `stock_exit=1` | `ok=True`, `files=18029`, `bytes=2840913396`, `stock_exit=1` (`export_wall_s=90.28s`) | **PASS** |
| 6b | **Release Smoke (`release_template`)** | `AC-OG-25` all pass; late `>=4.5 s/s`, `p99<=250ms`, RSS `<=2.2 GiB` | `AC-OG-25` **`5.58 s/s`** (`ov=47/50`, contender `s=6`); late **`5.2 s/s`**, `p99=280.0ms` (`>250ms`); RSS `1396.7` -> **`2632.4 MB`** (`>2252.8 MB`); `Y1400 load` `0.749/0.739/0.748s` | **CONCERNS** |

## 2. All 20 Fresh Wave 13B Soak Runs (Full Metrics)

| Run | `sr/r2r` | `money_gap` | `P2` | Wars/Shat/Sch/Ruins | Heg (`maxR`) | Era #2 | `KD` end (`in/tot`) | Seasonal `NA` | `HT` (`asc/dth/min`) | `AC-NA-19` (`p50/mean`) | `W_max` | `lint` (`verb`) | `sem` (`shat_t6/dup_ruin`) | `bio_vi` | Rel 7-col (`ov/dup/sd/swd/swsp/rem/swk`) | Max UTF-8 MiB |
|---|---:|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `cycle13-standard-seed11-200y` | `4/4`/`4/4` | `2.64e-07` | `T` | `45/8/7/42` | `9` (`1.06`) | `waning_qi` | `218` (`7/7`) | `49-62` | `2/1/4` | `8.0/7.32` | `11.50y` | `0` (`5`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/1` | `39.09` |
| `cycle13-standard-seed11-400y` | `4/4`/`4/4` | `2.64e-07` | `T` | `165/24/19/102` | `21` (`1.18`) | `waning_qi` | `215` (`8/8`) | `46-62` | `2/2/4` | `8.0/6.96` | `11.50y` | `0` (`5`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/1` | `44.48` |
| `cycle13-standard-seed23-200y` | `4/4`/`4/4` | `4.22e-07` | `T` | `66/11/9/44` | `7` (`1.05`) | `warring_sects` | `218` (`7/7`) | `47-67` | `4/3/3` | `8.0/7.29` | `11.25y` | `0` (`4`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `38.84` |
| `cycle13-standard-seed37-200y` | `4/4`/`4/4` | `2.38e-07` | `T` | `36/6/7/38` | `5` (`1.07`) | `immortal_ascendance` | `211` (`7/7`) | `49-67` | `2/2/3` | `8.0/7.36` | `12.00y` | `0` (`4`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `38.64` |
| `cycle13-standard-seed41-200y` | `4/4`/`4/4` | `3.67e-07` | `T` | `39/5/8/26` | `6` (`1.21`) | `warring_sects` | `216` (`7/7`) | `47-64` | `2/2/3` | `8.0/7.34` | `11.75y` | `0` (`8`) | `0` (`0/0`) | `0` | `0/0/1/0/0/0/0` | `38.54` |
| `cycle13-standard-seed53-200y` | `4/4`/`4/4` | `2.37e-07` | `T` | `54/7/8/23` | `3` (`1.05`) | `demon_tide` | `215` (`7/7`) | `47-63` | `2/1/4` | `8.0/7.28` | `12.00y` | `0` (`4`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `38.05` |
| `cycle13-standard-seed71-200y` | `4/4`/`4/4` | `2.52e-07` | `T` | `28/4/8/21` | `3` (`1.08`) | `warring_sects` | `214` (`7/7`) | `47-61` | `3/2/4` | `8.0/7.33` | `11.50y` | `0` (`4`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/2` | `37.76` |
| `cycle13-mortal-seed11-200y` | `2/4`/`4/4` | `2.24e-07` | `T` | `58/9/9/47` | `6` (`1.07`) | `demon_tide` | `215` (`7/7`) | `47-63` | `1/1/4` | `8.0/7.38` | `21.00y` | `0` (`2`) | `0` (`0/0`) | `0` | `0/0/1/0/0/0/0` | `42.30` |
| `cycle13-peaceful_dao-seed11-200y` | `4/4`/`4/4` | `3.69e-07` | `T` | `3/0/4/6` | `3` (`1.07`) | `immortal_ascendance` | `216` (`7/7`) | `48-66` | `2/1/4` | `8.0/7.45` | `11.75y` | `0` (`5`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `37.30` |
| `cycle13-turbulent_jianghu-seed11-200y` | `4/4`/`4/4` | `5.61e-07` | `T` | `174/20/17/128` | `14` (`1.01`) | `warring_sects` | `218` (`7/7`) | `48-63` | `1/2/3` | `8.0/7.02` | `11.00y` | `0` (`5`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `41.24` |
| `cycle13-cataclysmic_chaos-seed11-200y` | `4/4`/`4/4` | `4.12e-07` | `T` | `185/30/24/128` | `15` (`1.11`) | `waning_qi` | `220` (`7/7`) | `48-55` | `2/0/4` | `8.0/6.46` | `10.00y` | `0` (`4`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `43.10` |
| `cycle13-peaceful_dao-seed23-200y` | `4/4`/`4/4` | `3.15e-07` | `T` | `2/1/3/5` | `2` (`1.26`) | `golden_trade` | `217` (`7/7`) | `45-62` | `3/2/3` | `8.0/7.49` | `11.75y` | `0` (`2`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `37.23` |
| `cycle13-turbulent_jianghu-seed23-200y` | `4/4`/`4/4` | `7.55e-07` | `T` | `141/21/17/81` | `10` (`2.10`) | `demon_tide` | `217` (`7/7`) | `44-60` | `3/3/3` | `8.0/7.02` | `11.75y` | `0` (`4`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `39.76` |
| `cycle13-cataclysmic_chaos-seed23-200y` | `4/4`/`4/4` | `6.33e-07` | `T` | `182/31/23/110` | `5` (`1.89`) | `warring_sects` | `218` (`7/7`) | `43-58` | `2/1/4` | `8.0/6.48` | `11.00y` | `0` (`3`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `42.43` |
| `cycle13-peaceful_dao-seed37-200y` | `4/4`/`4/4` | `2.78e-07` | `T` | `0/0/5/4` | `3` (`1.26`) | `immortal_ascendance` | `220` (`7/7`) | `48-65` | `2/1/3` | `8.0/7.44` | `11.25y` | `0` (`4`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `36.97` |
| `cycle13-turbulent_jianghu-seed37-200y` | `4/4`/`4/4` | `4.13e-07` | `T` | `147/19/17/87` | `10` (`1.13`) | `warring_sects` | `215` (`7/7`) | `47-60` | `3/3/2` | `8.0/6.99` | `11.00y` | `0` (`7`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `39.69` |
| `cycle13-cataclysmic_chaos-seed37-200y` | `4/4`/`4/4` | `2.40e-06` | `T` | `184/30/24/98` | `8` (`2.45`) | `waning_qi` | `221` (`7/7`) | `42-51` | `4/3/2` | `8.0/6.53` | `10.75y` | `0` (`5`) | `1` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `42.76` |
| `cycle13-peaceful_dao-seed71-200y` | `4/4`/`4/4` | `4.00e-07` | `T` | `22/1/3/5` | `0` (`1.07`) | `golden_trade` | `221` (`7/7`) | `49-62` | `2/1/4` | `8.0/7.46` | `13.25y` | `0` (`7`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `37.27` |
| `cycle13-turbulent_jianghu-seed71-200y` | `4/4`/`4/4` | `6.47e-07` | `T` | `135/17/14/83` | `8` (`1.97`) | `demon_tide` | `215` (`7/7`) | `47-57` | `3/3/4` | `8.0/7.02` | `11.50y` | `0` (`6`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `40.31` |
| `cycle13-cataclysmic_chaos-seed71-200y` | `4/4`/`4/4` | `6.16e-07` | `T` | `203/30/22/111` | `8` (`2.60`) | `demon_tide` | `215` (`7/7`) | `41-51` | `2/1/4` | `8.0/6.38` | `10.25y` | `0` (`7`) | `0` (`0/0`) | `0` | `0/0/0/0/0/0/0` | `42.63` |

- **`AC-NA-19` `seclusion_insight` share note:** `seclusion_insight` is not emitted as a separate numeric share field in `phase4_gate2_soak.gd` JSON output (regex mentions in `grand-sim-v2-200y-samples.md`: `0`).
- **7-column Bio Rel totals across `31,362` sampled bios:** `ov=0, dup=0, sd=2, swd=0, swsp=0, rem=0, swk=4`.
  - Rel violation `cycle13-standard-seed11-200y`: `[{'eid': 'e80549', 'kind': 'sworn_sibling_kill_without_fallout', 'partner_id': 'p2690', 'pid': 'p1778', 'year': 1253}]`
  - Rel violation `cycle13-standard-seed11-400y`: `[{'eid': 'e80549', 'kind': 'sworn_sibling_kill_without_fallout', 'partner_id': 'p2690', 'pid': 'p1778', 'year': 1253}]`
  - Rel violation `cycle13-standard-seed41-200y`: `[{'kind': 'spouse_as_disciple', 'partner_id': 'p2380', 'pid': 'p182'}]`
  - Rel violation `cycle13-standard-seed71-200y`: `[{'eid': 'e178997', 'kind': 'sworn_sibling_kill_without_fallout', 'partner_id': 'p456', 'pid': 'p23', 'year': 1323}, {'eid': 'e178997', 'kind': 'sworn_sibling_kill_without_fallout', 'partner_id': 'p23', 'pid': 'p456', 'year': 1323}]`
  - Rel violation `cycle13-mortal-seed11-200y`: `[{'kind': 'spouse_as_disciple', 'partner_id': 'p2684', 'pid': 'p1027'}]`
  - Semantic violation `cycle13-cataclysmic_chaos-seed37-200y`: `[{"detail": "master smiths :: Soon after cold dew faded past the lower steps, Nghê Bách Đoán bound the finished treatise Nghê Azure Phoenix Soul Method, proud to pass an ori", "eid": "e8709", "kind": "technique_not_forged", "pid": "p1436"}]`
- **Mortal mode telemetry (`cycle13-mortal-seed11-200y`):** `mortal_successions=3`, `mortal_seasons_played=800`, `mortal_post_death_observer_seasons=0`, `mortal_heirs_seen_at_death=3`, `last_heir_source=player_action_adopt`, `mortal_status_at_death=succession`, `mortal_succession_fail_reasons=[]`, `player_action_children_adopted=4`, `mortal_breakthrough_successes=0/12`, `player_action_dao_lu_formed=0`, `player_action_disciples_recruited=0`, `player_action_refused=0/4`.
  - **Mortal save/reload `lvr` failures (`2/4`):** `s=500->end=516` (`s1_div=[]`, `end_div=['events', 'items', 'lineages', 'markets', 'people', 'player', 'ratings', 'regions', 'sects', 'session_meta', 'ties', 'world_other']`); `s=784->end=800` (`s1_div=[]`, `end_div=['events', 'markets', 'people', 'regions', 'sects', 'ties', 'world_other']`)
- **Standard 6-seed HT turnover values:** `[('seed11', 3), ('seed23', 7), ('seed37', 4), ('seed41', 4), ('seed53', 3), ('seed71', 5)]`.

## 3. `Era #2` Archetypes Per Preset & Across 6 Standard 200y Seeds

- **Standard 6 seeds `era2_distinct_count` = `4`**: `seed11` -> `waning_qi`, `seed23` -> `warring_sects`, `seed37` -> `immortal_ascendance`, `seed41` -> `warring_sects`, `seed53` -> `demon_tide`, `seed71` -> `warring_sects`
- **`peaceful_dao`** (`2` distinct): `seed11` -> `immortal_ascendance`, `seed23` -> `golden_trade`, `seed37` -> `immortal_ascendance`, `seed71` -> `golden_trade`
- **`standard`** (`3` distinct): `seed11` -> `waning_qi`, `seed23` -> `warring_sects`, `seed37` -> `immortal_ascendance`, `seed71` -> `warring_sects`
- **`turbulent_jianghu`** (`2` distinct): `seed11` -> `warring_sects`, `seed23` -> `demon_tide`, `seed37` -> `warring_sects`, `seed71` -> `demon_tide`
- **`cataclysmic_chaos`** (`3` distinct): `seed11` -> `waning_qi`, `seed23` -> `warring_sects`, `seed37` -> `waning_qi`, `seed71` -> `demon_tide`

## 4. Per-Checkpoint Save Sizes (UTF-8 MiB / Gzip-TTDB MiB / Load s, incl. `Y1600`)

| Run | Checkpoints |
|---|---|
| `cycle13-standard-seed11-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.50s)` · `Y60_s240`: `-1.00/4.07 MiB (0.86s)` · `Y100_s400`: `-1.00/4.45 MiB (1.10s)` · `Y180_s720`: `-1.00/4.59 MiB (1.17s)` · `Y200_s800`: `39.09/4.69 MiB (1.10s)` |
| `cycle13-standard-seed11-400y` | `Y0_s0`: `-1.00/2.27 MiB (0.50s)` · `Y60_s240`: `-1.00/4.07 MiB (0.90s)` · `Y100_s400`: `-1.00/4.45 MiB (1.24s)` · `Y200_s800`: `-1.00/4.69 MiB (1.35s)` · `Y300_s1200`: `-1.00/4.91 MiB (1.69s)` · `Y400_s1600`: `44.48/5.22 MiB (1.37s)` |
| `cycle13-standard-seed23-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.46s)` · `Y60_s240`: `-1.00/4.09 MiB (0.86s)` · `Y100_s400`: `-1.00/4.39 MiB (1.06s)` · `Y200_s800`: `38.84/4.65 MiB (1.31s)` |
| `cycle13-standard-seed37-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.49s)` · `Y60_s240`: `-1.00/4.07 MiB (0.90s)` · `Y100_s400`: `-1.00/4.44 MiB (1.12s)` · `Y200_s800`: `38.64/4.65 MiB (1.38s)` |
| `cycle13-standard-seed41-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.51s)` · `Y60_s240`: `-1.00/4.07 MiB (0.87s)` · `Y100_s400`: `-1.00/4.39 MiB (1.14s)` · `Y200_s800`: `38.54/4.63 MiB (1.10s)` |
| `cycle13-standard-seed53-200y` | `Y0_s0`: `-1.00/2.26 MiB (0.47s)` · `Y60_s240`: `-1.00/4.07 MiB (0.82s)` · `Y100_s400`: `-1.00/4.36 MiB (1.05s)` · `Y200_s800`: `38.05/4.57 MiB (1.15s)` |
| `cycle13-standard-seed71-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.52s)` · `Y60_s240`: `-1.00/4.07 MiB (0.89s)` · `Y100_s400`: `-1.00/4.39 MiB (1.07s)` · `Y200_s800`: `37.76/4.55 MiB (1.36s)` |
| `cycle13-mortal-seed11-200y` | `Y0_s0`: `-1.00/2.45 MiB (0.48s)` · `Y60_s240`: `-1.00/4.69 MiB (1.10s)` · `Y100_s400`: `-1.00/5.07 MiB (1.43s)` · `Y200_s800`: `42.30/5.36 MiB (1.39s)` |
| `cycle13-peaceful_dao-seed11-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.45s)` · `Y60_s240`: `-1.00/4.06 MiB (0.80s)` · `Y100_s400`: `-1.00/4.36 MiB (0.98s)` · `Y200_s800`: `37.30/4.53 MiB (0.88s)` |
| `cycle13-turbulent_jianghu-seed11-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.51s)` · `Y60_s240`: `-1.00/4.21 MiB (1.01s)` · `Y100_s400`: `-1.00/4.49 MiB (1.35s)` · `Y200_s800`: `41.24/4.85 MiB (1.60s)` |
| `cycle13-cataclysmic_chaos-seed11-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.49s)` · `Y60_s240`: `-1.00/4.21 MiB (1.01s)` · `Y100_s400`: `-1.00/4.59 MiB (1.44s)` · `Y200_s800`: `43.10/4.94 MiB (1.49s)` |
| `cycle13-peaceful_dao-seed23-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.48s)` · `Y60_s240`: `-1.00/4.05 MiB (0.81s)` · `Y100_s400`: `-1.00/4.33 MiB (0.87s)` · `Y200_s800`: `37.23/4.52 MiB (1.15s)` |
| `cycle13-turbulent_jianghu-seed23-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.49s)` · `Y60_s240`: `-1.00/4.18 MiB (0.98s)` · `Y100_s400`: `-1.00/4.43 MiB (1.25s)` · `Y200_s800`: `39.76/4.70 MiB (1.55s)` |
| `cycle13-cataclysmic_chaos-seed23-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.49s)` · `Y60_s240`: `-1.00/4.29 MiB (0.95s)` · `Y100_s400`: `-1.00/4.47 MiB (1.23s)` · `Y200_s800`: `42.43/4.87 MiB (1.54s)` |
| `cycle13-peaceful_dao-seed37-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.48s)` · `Y60_s240`: `-1.00/4.02 MiB (0.77s)` · `Y100_s400`: `-1.00/4.34 MiB (0.99s)` · `Y200_s800`: `36.97/4.50 MiB (1.22s)` |
| `cycle13-turbulent_jianghu-seed37-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.51s)` · `Y60_s240`: `-1.00/4.18 MiB (0.93s)` · `Y100_s400`: `-1.00/4.44 MiB (1.24s)` · `Y200_s800`: `39.69/4.70 MiB (1.48s)` |
| `cycle13-cataclysmic_chaos-seed37-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.51s)` · `Y60_s240`: `-1.00/4.20 MiB (0.98s)` · `Y100_s400`: `-1.00/4.43 MiB (1.24s)` · `Y200_s800`: `42.76/4.91 MiB (1.36s)` |
| `cycle13-peaceful_dao-seed71-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.47s)` · `Y60_s240`: `-1.00/4.02 MiB (0.79s)` · `Y100_s400`: `-1.00/4.34 MiB (1.06s)` · `Y200_s800`: `37.27/4.53 MiB (1.19s)` |
| `cycle13-turbulent_jianghu-seed71-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.56s)` · `Y60_s240`: `-1.00/4.18 MiB (0.98s)` · `Y100_s400`: `-1.00/4.42 MiB (1.20s)` · `Y200_s800`: `40.31/4.74 MiB (1.57s)` |
| `cycle13-cataclysmic_chaos-seed71-200y` | `Y0_s0`: `-1.00/2.27 MiB (0.50s)` · `Y60_s240`: `-1.00/4.21 MiB (0.95s)` · `Y100_s400`: `-1.00/4.47 MiB (1.28s)` · `Y200_s800`: `42.63/4.88 MiB (1.27s)` |

## 5. All Three `AC-OG-30` Full-50y Auto-Pause Bands (`0` / `4 [7,14]` / `16 [12,28]`)

| Run | `0`-watched `[2,8]` (in/tot · mean · windows) | `4`-watched `[7,14]` (in/tot · mean · windows) | `16`-watched `[12,28]` (in/tot · mean · windows · refills) |
|---|---|---|---|
| `cycle13-standard-seed11-200y` | `4/4` · `4.75` (1200_1250:3, 1250_1300:5, 1300_1350:6, 1350_1400:5) | `4/4` · `9.75` (1200_1250:9, 1250_1300:7, 1300_1350:11, 1350_1400:11, 1400_1450:1) | `4/4` · `22.0` (1200_1250:19, 1250_1300:23, 1300_1350:25, 1350_1400:21; refills=`46`) |
| `cycle13-standard-seed11-400y` | `8/8` · `4.88` (1200_1250:3, 1250_1300:5, 1300_1350:6, 1350_1400:5, 1400_1450:5, 1450_1500:5, 1500_1550:5, 1550_1600:5) | `7/8` · `8.75` (1200_1250:9, 1250_1300:7, 1300_1350:11, 1350_1400:11, 1400_1450:9, 1450_1500:9, 1500_1550:6, 1550_1600:8) | `8/8` · `20.38` (1200_1250:19, 1250_1300:23, 1300_1350:25, 1350_1400:21, 1400_1450:21, 1450_1500:19, 1500_1550:17, 1550_1600:18; refills=`63`) |
| `cycle13-standard-seed23-200y` | `4/4` · `5.75` (1200_1250:4, 1250_1300:7, 1300_1350:7, 1350_1400:4, 1400_1450:1) | `4/4` · `11.0` (1200_1250:10, 1250_1300:12, 1300_1350:11, 1350_1400:11) | `4/4` · `20.75` (1200_1250:22, 1250_1300:19, 1300_1350:21, 1350_1400:21; refills=`48`) |
| `cycle13-standard-seed37-200y` | `4/4` · `5.0` (1200_1250:2, 1250_1300:7, 1300_1350:5, 1350_1400:6) | `4/4` · `9.5` (1200_1250:7, 1250_1300:10, 1300_1350:11, 1350_1400:10) | `4/4` · `20.75` (1200_1250:20, 1250_1300:22, 1300_1350:21, 1350_1400:20; refills=`52`) |
| `cycle13-standard-seed41-200y` | `4/4` · `4.25` (1200_1250:3, 1250_1300:3, 1300_1350:6, 1350_1400:5) | `4/4` · `11.0` (1200_1250:9, 1250_1300:11, 1300_1350:14, 1350_1400:10) | `4/4` · `21.25` (1200_1250:20, 1250_1300:22, 1300_1350:22, 1350_1400:21; refills=`44`) |
| `cycle13-standard-seed53-200y` | `4/4` · `4.25` (1200_1250:4, 1250_1300:3, 1300_1350:4, 1350_1400:6) | `3/4` · `9.75` (1200_1250:10, 1250_1300:6, 1300_1350:13, 1350_1400:10) | `4/4` · `22.0` (1200_1250:21, 1250_1300:22, 1300_1350:22, 1350_1400:22, 1400_1450:1; refills=`50`) |
| `cycle13-standard-seed71-200y` | `4/4` · `5.0` (1200_1250:5, 1250_1300:4, 1300_1350:5, 1350_1400:6) | `3/4` · `10.0` (1200_1250:11, 1250_1300:6, 1300_1350:12, 1350_1400:11) | `4/4` · `21.75` (1200_1250:17, 1250_1300:23, 1300_1350:25, 1350_1400:22; refills=`57`) |
| `cycle13-mortal-seed11-200y` | `4/4` · `4.5` (1200_1250:4, 1250_1300:4, 1300_1350:5, 1350_1400:5) | `4/4` · `8.75` (1200_1250:7, 1250_1300:8, 1300_1350:9, 1350_1400:11) | `4/4` · `20.0` (1200_1250:20, 1250_1300:18, 1300_1350:22, 1350_1400:19, 1400_1450:1; refills=`44`) |
| `cycle13-peaceful_dao-seed11-200y` | `3/4` · `2.75` (1200_1250:1, 1250_1300:4, 1300_1350:4, 1350_1400:2) | `3/4` · `7.5` (1200_1250:7, 1250_1300:6, 1300_1350:10, 1350_1400:7) | `4/4` · `19.75` (1200_1250:20, 1250_1300:21, 1300_1350:19, 1350_1400:19; refills=`46`) |
| `cycle13-turbulent_jianghu-seed11-200y` | `4/4` · `5.75` (1200_1250:4, 1250_1300:6, 1300_1350:7, 1350_1400:6) | `4/4` · `9.75` (1200_1250:8, 1250_1300:12, 1300_1350:10, 1350_1400:9) | `4/4` · `21.75` (1200_1250:21, 1250_1300:24, 1300_1350:20, 1350_1400:22; refills=`47`) |
| `cycle13-cataclysmic_chaos-seed11-200y` | `4/4` · `7.0` (1200_1250:6, 1250_1300:8, 1300_1350:8, 1350_1400:6) | `4/4` · `11.0` (1200_1250:12, 1250_1300:10, 1300_1350:11, 1350_1400:11) | `4/4` · `23.25` (1200_1250:24, 1250_1300:24, 1300_1350:22, 1350_1400:22, 1400_1450:1; refills=`55`) |
| `cycle13-peaceful_dao-seed23-200y` | `4/4` · `2.75` (1200_1250:2, 1250_1300:3, 1300_1350:3, 1350_1400:3) | `4/4` · `8.5` (1200_1250:9, 1250_1300:8, 1300_1350:8, 1350_1400:9) | `4/4` · `20.25` (1200_1250:17, 1250_1300:21, 1300_1350:23, 1350_1400:20; refills=`41`) |
| `cycle13-turbulent_jianghu-seed23-200y` | `4/4` · `5.75` (1200_1250:5, 1250_1300:7, 1300_1350:5, 1350_1400:6) | `4/4` · `10.5` (1200_1250:10, 1250_1300:13, 1300_1350:10, 1350_1400:9) | `4/4` · `22.75` (1200_1250:24, 1250_1300:27, 1300_1350:21, 1350_1400:19; refills=`45`) |
| `cycle13-cataclysmic_chaos-seed23-200y` | `4/4` · `6.25` (1200_1250:6, 1250_1300:6, 1300_1350:7, 1350_1400:6) | `4/4` · `9.5` (1200_1250:9, 1250_1300:11, 1300_1350:10, 1350_1400:8) | `4/4` · `21.5` (1200_1250:19, 1250_1300:25, 1300_1350:24, 1350_1400:18; refills=`51`) |
| `cycle13-peaceful_dao-seed37-200y` | `4/4` · `2.5` (1200_1250:2, 1250_1300:3, 1300_1350:2, 1350_1400:2, 1400_1450:1) | `4/4` · `8.5` (1200_1250:8, 1250_1300:7, 1300_1350:8, 1350_1400:10, 1400_1450:1) | `4/4` · `20.0` (1200_1250:20, 1250_1300:20, 1300_1350:21, 1350_1400:19; refills=`50`) |
| `cycle13-turbulent_jianghu-seed37-200y` | `4/4` · `5.75` (1200_1250:4, 1250_1300:8, 1300_1350:5, 1350_1400:6) | `4/4` · `10.25` (1200_1250:9, 1250_1300:12, 1300_1350:11, 1350_1400:9) | `4/4` · `21.25` (1200_1250:20, 1250_1300:27, 1300_1350:20, 1350_1400:18; refills=`45`) |
| `cycle13-cataclysmic_chaos-seed37-200y` | `4/4` · `7.5` (1200_1250:6, 1250_1300:7, 1300_1350:10, 1350_1400:7) | `4/4` · `10.0` (1200_1250:11, 1250_1300:10, 1300_1350:11, 1350_1400:8) | `4/4` · `24.0` (1200_1250:22, 1250_1300:25, 1300_1350:25, 1350_1400:23, 1400_1450:1; refills=`50`) |
| `cycle13-peaceful_dao-seed71-200y` | `4/4` · `3.5` (1200_1250:4, 1250_1300:3, 1300_1350:5, 1350_1400:2) | `4/4` · `9.0` (1200_1250:9, 1250_1300:9, 1300_1350:10, 1350_1400:8) | `4/4` · `21.0` (1200_1250:22, 1250_1300:21, 1300_1350:20, 1350_1400:21; refills=`43`) |
| `cycle13-turbulent_jianghu-seed71-200y` | `4/4` · `6.5` (1200_1250:5, 1250_1300:7, 1300_1350:7, 1350_1400:7) | `4/4` · `9.75` (1200_1250:10, 1250_1300:9, 1300_1350:10, 1350_1400:10) | `4/4` · `22.25` (1200_1250:21, 1250_1300:24, 1300_1350:22, 1350_1400:22; refills=`50`) |
| `cycle13-cataclysmic_chaos-seed71-200y` | `4/4` · `6.5` (1200_1250:5, 1250_1300:8, 1300_1350:6, 1350_1400:7) | `4/4` · `10.75` (1200_1250:11, 1250_1300:11, 1300_1350:11, 1350_1400:10) | `4/4` · `22.5` (1200_1250:24, 1250_1300:24, 1300_1350:21, 1350_1400:21; refills=`75`) |

## 6. 4-Seed Preset Authority Matrix (`Kendall τ`, `16` Series)

| Seed | Metric | `[peaceful_dao, standard, turbulent_jianghu, cataclysmic_chaos]` | `τ` |
|---:|---|---|---:|
| `11` | `wars` | `[3, 45, 174, 185]` | **`1.000`** |
| `11` | `shatters` | `[0, 8, 20, 30]` | **`1.000`** |
| `11` | `schisms` | `[4, 7, 17, 24]` | **`1.000`** |
| `11` | `ruins` | `[6, 42, 128, 128]` | **`0.833`** |
| `23` | `wars` | `[2, 66, 141, 182]` | **`1.000`** |
| `23` | `shatters` | `[1, 11, 21, 31]` | **`1.000`** |
| `23` | `schisms` | `[3, 9, 17, 23]` | **`1.000`** |
| `23` | `ruins` | `[5, 44, 81, 110]` | **`1.000`** |
| `37` | `wars` | `[0, 36, 147, 184]` | **`1.000`** |
| `37` | `shatters` | `[0, 6, 19, 30]` | **`1.000`** |
| `37` | `schisms` | `[5, 7, 17, 24]` | **`1.000`** |
| `37` | `ruins` | `[4, 38, 87, 98]` | **`1.000`** |
| `71` | `wars` | `[22, 28, 135, 203]` | **`1.000`** |
| `71` | `shatters` | `[1, 4, 17, 30]` | **`1.000`** |
| `71` | `schisms` | `[3, 8, 14, 22]` | **`1.000`** |
| `71` | `ruins` | `[5, 21, 83, 111]` | **`1.000`** |

- Note: `wars` uses `cycle2_kpis.wars_declared_total`; `shatters`, `schisms`, `ruins` use `phase2_gates`. Perfect `τ = 1.000`: **`15/16`** (`seed 11 ruins` tied at `128` cap between `turbulent_jianghu` and `cataclysmic_chaos`, `τ = 0.833`).

## 7. 4-Way Parallel `--god-rollback-soak` (`cycle13-god-rollback-soak.json`)

- **Overall `all_ok`:** `False` · **`reported_max_money_gap_abs`:** `9.805080480873585e-08` · **`scanned_entry_max_money_gap_abs`:** `1.262524165213108e-07` · **`max_orphaned_ripples`:** `0` · **`wall_s`:** `986.23`
- **`early_s11`:** `all_ok=True`, `decrees=25/25`, `seeds=10/10`, `rb_hash=35/35`, `rep_hash=35/35`, `batch_ok=True` (`batch_rb_gap=8.897040970623493e-08`, `batch_rep_gap=4.394678398966789e-09`), `evict_ok=True` (`evict_gap=2.5553163141012192e-08`), `reported_max_gap=8.897040970623493e-08`, `scanned_entry_max_gap=8.897040970623493e-08`, `orphans=0`, `wall_s=521.23`
- **`early_s23`:** `all_ok=True`, `decrees=25/25`, `seeds=10/10`, `rb_hash=35/35`, `rep_hash=35/35`, `batch_ok=True` (`batch_rb_gap=4.3888576328754425e-08`, `batch_rep_gap=3.7834979593753815e-08`), `evict_ok=True` (`evict_gap=3.4313416108489037e-08`), `reported_max_gap=4.3888576328754425e-08`, `scanned_entry_max_gap=8.63510649651289e-08`, `orphans=0`, `wall_s=520.55`
- **`early_s37`:** `all_ok=True`, `decrees=25/25`, `seeds=10/10`, `rb_hash=35/35`, `rep_hash=35/35`, `batch_ok=True` (`batch_rb_gap=3.4633558243513107e-09`, `batch_rep_gap=2.4738255888223648e-08`), `evict_ok=True` (`evict_gap=3.282912075519562e-08`), `reported_max_gap=3.282912075519562e-08`, `scanned_entry_max_gap=9.656650945544243e-08`, `orphans=0`, `wall_s=524.7`
- **`late_y1380_s11`:** `all_ok=False`, `decrees=25/25`, `seeds=10/10`, `rb_hash=35/35`, `rep_hash=35/35`, `batch_ok=False` (`batch_rb_gap=3.047171048820019e-08`, `batch_rep_gap=9.805080480873585e-08`), `evict_ok=True` (`evict_gap=5.2677933126688e-09`), `reported_max_gap=9.805080480873585e-08`, `scanned_entry_max_gap=1.262524165213108e-07`, `orphans=0`, `wall_s=971.4200000000001`
  - Rejected `apply_ok=False`: `[('decree', 'bless_bloodline', 'dao_lineage_cap_exceeded'), ('story_seed', 'rise_of_new_dynasty', 'dao_lineage_cap_exceeded')]`
  - `batch_sequence.failed_ops`: `['apply:bless_bloodline:dao_lineage_cap_exceeded', 'replay:bless_bloodline:dao_lineage_cap_exceeded']`
- **Improved vs Cycle 12:** The Cycle 12 `15,325-241,884` post-`grant_stones` `money_gap_after_rollback` regression is completely gone (`<= 1.26e-07` across every decree/seed/batch/eviction entry). `early_s11`, `early_s23`, and `early_s37` all pass `all_ok=True`; `late_y1380_s11` `trigger_event` and `found_sect` now pass.
- **Remaining blocker:** `late_y1380_s11` hits `dao_lineage_cap_exceeded` on `decree:bless_bloodline` (and inside `batch_sequence`) plus `story_seed:rise_of_new_dynasty`.

## 8. Headless UI Crawl (`ui-crawl-cycle13-grand-sim-2026-12-23.json`)

- **Screens visited:** `1103`
- **`bare_vi_in_en_count`:** **`0`** (Cycle 12: `264`)
- **`annotated_vi_in_en_count`:** `511` (Cycle 12: `511`)
- **`truncated_label_count`:** `1425` (Cycle 12: `1425`; top suites: `[('grand_sim_v2_p4_en_PSEUDO', 383), ('emergent_arcs_en', 191), ('emergent_arcs_en_PSEUDO', 186), ('emergent_arcs_vi', 154), ('mid_en', 88), ('observer_en', 84), ('mid_vi', 73), ('post_load_en', 73)]`)
- **`layout_findings_count`:** **`0`** (Cycle 12: `18`)
- **`text_findings_count`:** `0` · **`runtime_findings_count`:** `0` · **`orphan_delta`:** `0`
  - Sample `annotated_vi_in_en`: `early_en/1920x1080/HUD/Z5` — `trúc cơ in: • Toward Foundation Establishment: Trúc Cơ Đan needs: Đan Đạo 0/2 (craft lesser pills to train); Hoàng Tinh Sâm ≥40y x2:`
  - Sample `annotated_vi_in_en`: `early_en/1920x1080/Window:character:player:fate` — `trúc cơ in: Foundation (Trúc Cơ)`
  - Sample `annotated_vi_in_en`: `early_en/1920x1080/Window:character:npc:interact` — `đạo lữ in: Bound by a sworn Dao Companion (Đạo Lữ) vow.`
  - Sample `annotated_vi_in_en`: `early_en/1920x1080/Window:character:npc:interact` — `đạo lữ in: Bound by a sworn Dao Companion (Đạo Lữ) vow.`
  - Sample `annotated_vi_in_en`: `early_en/1920x1080/Window:character:npc:overview` — `đạo lữ in: Bound by a sworn Dao Companion (Đạo Lữ) vow.`
  - Sample `annotated_vi_in_en`: `early_en/1920x1080/Window:character:npc:overview` — `đạo lữ in: Bound by a sworn Dao Companion (Đạo Lữ) vow.`

## 9. Full 43-Suite GdUnit4 Sweep (`--jobs 6`) & Isolated Re-Run

- **6-wide sweep (`cycle13-gdunit4.log`):** `== FAIL: 497 cases across 43 units in 6 buckets (jobs=6) | wall 251.9s | serial-sum 944.3s | speedup 3.75x | slowest B03 251.9s (tests/unit/narrative/narrative_chronicle_and_wiki_test.gd (+12 more)) | 1/6 buckets failed (0 err, 2 fail) ==` · `EXIT_GDUNIT4=1`
- **Isolated re-run (`cycle13-gdunit4-isolate.log`):** `== FAIL: 4 cases across 1 units in 1 buckets (jobs=1) | wall 13.6s | serial-sum 13.5s | speedup 1.00x | slowest B01 13.5s (tests/unit/world/test_cycle4_cast_and_sim.gd) | 1/1 buckets failed (0 err, 2 fail) ==` (`ISOLATE_BAD=1`, `EXIT_ISOLATE=1`, `WALL_S=13.8`):
  1. `tests/unit/world/test_cycle4_cast_and_sim.gd:446/452` (`0` errors, `2` assertion failures): `per-opponent duel cap strictly holds <= 2 memories against p_riv1: expected <2> got <0>` and `evicted lower-weight older defeats, kept both duel_win entries (got []): expected true`.
- **Fixed vs Cycle 12 (all 3 Cycle 12 failures now PASS):** `god_mode_v2_conservation_fuzz_test.gd` (11/11), `map_lenses_v2_test.gd`, and `ui_rankings_window_test.gd`.

## 10. 30 Live Vulkan Forward+ PNGs & Direct Visual Inspection

- `PNG_COUNT=30 STALE_COUNT=0 BAD_RUNS=0 TOTAL_WALL_S=355.89 STALE=[]`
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
- `P4_QA_INFO p4-01 active_lens=sect_realms pins=48 z4_w=536.0 legend_mismatches=0 label_overlaps=0 tracked_rgb={ "Thiên Xu Tông": "#C41E2A", "Tùng Đào Cung": "#223FA8", "Phượng Minh Cung": "#88B016", "Lạc Hà Tông": "#E0D418", "Thính Vũ Lâu": "#7E26AD", "Băng Tâm Các": "#0A7A72", "Thúy Vi Tông": "#DE6810" }`
- `P4_QA_SECT_RGB [p4-01-seed11] s1_9={"s1":"#C41E2A","s2":"#223FA8","s3":"#E0D418","s4":"#7E26AD","s5":"#0A7A72","s6":"#DE6810","s7":"#88B016","s8":"#7C7A72","s9":"#12B0CC"} all_count=48`
- `P4_QA_INFO [p4-01] occluded_sect_labels=0 pin_discs=0 travelers=0 buildings=0 routes=0 | occluded_pills=0 pill_trav=0 pill_bld=0 pill_rt=0 | counts(labels=7 pills=6 pins=48 trav=0 bld=21 rt_rects=0 rt_segs=0) map_api=0`
- `P4_QA_INFO p4-03 active_lens=titans_relics pins=31 clusters=-1 all_4_ok=true kinds={ "ht_titan": 3, "na_titan": 11, "relic": 16, "relic_lure": 1 }`
- `P4_QA_INFO [p4-03] occluded_cluster_badges=0`
- `P4_QA_INFO p4-15 colorblind=true active_lens=titans_relics pins=31 all_4_ok=true kinds={ "ht_titan": 3, "na_titan": 11, "relic": 16, "relic_lure": 1 } cb_legend=["ht_titan=#B8142A", "na_titan=#642CA9", "relic=#F2D600", "relic_lure=#56B4E9"]`
- `P4_QA_INFO p4-15b colorblind=true active_lens=sect_realms pins=48 cb_realms=["s1=#005EC2", "s2=#DC8600", "s7=#FFF760", "s3=#F8B8D0", "s4=#1CAEE8", "s5=#661400", "s6=#00926E", "s12=#1C1254", "s9=#5C1432", "minor_sects=#888888"]`
- `P4_QA_INFO p4-05 finder_rows=50 trait=ambitious drama=true sort=momentum compact=false win_w=1328.0`
- `P4_QA_INFO p4-11 checkpoints=1 picker_vis=false picker_sel='' warn_lbl='Rollback will also undo the previous decree from Y1215 (Bless Bloodline) · 4 seasons left.' rollback_disabled=false rollback_icon_real=true warn_visible=true slot=divine_checkpoint_11_09882e50_1 rollback_text=Rollback (Y1215 · Bless Bloodline)`
- `P4_QA_INFO p4-11b rollback_cb_ok=true rb_btn_exists=true warn_visible_after=false active_toasts_after=1 year=1215`
- `P4_QA_INFO loaded late-game save user://cycle13_saves/gate2_s11_n720 at Y1380`
- `P4_QA_INFO p4-09 year=1380 active_lens=sect_realms pins=65 label_overlaps=0 tracked_rgb={ "Tùng Đào Cung": "#223FA8", "Thính Vũ Lâu": "#7E26AD", "Lạc Hà Tông": "#E0D418", "Băng Tâm Các": "#0A7A72", "Thúy Vi Tông": "#DE6810", "Phượng Minh Cung": "#88B016" } immutable_rgb_ok=true`
- `P4_QA_INFO [p4-09] occluded_sect_labels=0 pin_discs=0 travelers=0 buildings=0 routes=0 | occluded_pills=0 pill_trav=0 pill_bld=0 pill_rt=0 | counts(labels=9 pills=6 pins=65 trav=0 bld=23 rt_rects=0 rt_segs=0) map_api=0`
- `P4_QA_INFO p4-07 year=1380 wl_tab=ledger mode=pop_realms`
- `P4_QA_INFO p4-10 year=1380 wl_tab=ledger mode=high_realms`
- `P4_QA_INFO p4-12 year=1380 watched=3 watch_btn='' spotlight_cards=3 spotlight_vis=false opened_pid=p1115`
- `P4_QA_INFO p4-12b year=1380 watched=4 z6_open=false spotlight_cards=4 spotlight_vis=true`
- `P4_QA_WARN [p4-12b] occluded_sect_labels=1 (pin_discs=0 travelers=0 buildings=1 routes=0) occluded_pills=0 (travelers=0 buildings=0 routes=0) map_api=0`
- `P4_QA_INFO [p4-12b] occluded_sect_labels=1 pin_discs=0 travelers=0 buildings=1 routes=0 | occluded_pills=0 pill_trav=0 pill_bld=0 pill_rt=0 | counts(labels=9 pills=6 pins=65 trav=1 bld=23 rt_rects=0 rt_segs=8) map_api=0`
- `P4_QA_INFO p4-14 menu_vis=true preset_opt_vis=true selected_preset=turbulent_jianghu items=4`
- `P4_QA_INFO p4-16 parent_master_pick={"children":0,"disciples":11,"masters":1,"parents":0,"pid":"p16"}`
- `P4_QA_INFO git_branch=t3/living-world-grand-sim-depth res=1080 locale=vi seed=11`
- `P4_QA_INFO p4-04 active_lens=legacy_ruins pins=22 ruins=2 scarred=0 lineages=20`
- `P4_QA_INFO [p4-04] occluded_cluster_badges=0`
- `P4_QA_INFO p4-08 bio_pid=p673 mems=4 gens=3 relatives=15 has_ms=true`
- `P4_QA_INFO loaded late-game VI save user://cycle13_saves/gate2_s11_n720 at Y1380`
- `P4_QA_INFO p4-13 year=1380 active_lens=legacy_ruins pins=40 ruins=23 scarred=0 lineages=17`
- `P4_QA_INFO [p4-13] occluded_cluster_badges=0`
- `P4_QA_INFO [p4-13] occluded_sect_labels=0 pin_discs=0 travelers=0 buildings=0 routes=0 | occluded_pills=0 pill_trav=0 pill_bld=0 pill_rt=0 | counts(labels=9 pills=23 pins=40 trav=0 bld=23 rt_rects=0 rt_segs=0) map_api=0`
- `P4_QA_INFO git_branch=t3/living-world-grand-sim-depth res=720 locale=vi seed=11`
- `P4_QA_INFO p4-02 active_lens=live_dramas pins=48 z4_w=448.0 z1_clock_w=655.0 era_w=122.0 popover_vis=true`
- `P4_QA_INFO p4-06 finder_w=540.0 compact=true drawer_x=864.0 corridor=308.0 viewport_rows=4 tip_opened=true`
- **Direct visual inspection (14 fresh PNGs: `p3-06`, `p3-08`, `p3-09`, `p4-01`, `p4-03`, `p4-07`, `p4-09`, `p4-11`, `p4-11b`, `p4-12`, `p4-12b`, `p4-14`, `p4-15`, `p4-15b`):**
  - **EN Spotlight bare-VI leak resolved visually:** all bottom-left Spotlight cards across `p3-06`, `p3-08`, `p3-09`, `p4-01`, `p4-03`, `p4-09`, `p4-11`, `p4-11b`, `p4-12b`, `p4-15`, `p4-15b` now render English realms (`Nascent Soul · Mid/Early/Late/Peak`, `Deity Trans. · Early/Peak`, `Core Formation · Peak`).
  - **New/visible Spotlight subtitle duplication nit:** `Vệ Tinh Hàn` (`p3-06`, `p3-08`, `p3-09`) and `Hứa Thanh Đào` (`p4-01`, `p4-03`, `p4-11`, `p4-11b`, `p4-15`, `p4-15b`) render their realm/sect subtitle duplicated on lines 2 and 3 instead of an activity line; in `p4-12b`, `Bạc Hải Âm` and `Mạc Phong Ẩn` omit line 3.
  - **`p4-12b` occlusion confirmed visually:** probe reports `occluded_sect_labels=1 (buildings=1 routes=0)` (down from `3 routes=3` in Cycle 12). Visually, the `#5` sect estate/pin overlaps the `Ô`/`N` glyphs of `THÚY VI TÔNG`, and the amber dashed travel line running from southwest `LẠC HÀ TÔNG` toward `#5` also visually approaches `LẠC HÀ TÔNG`'s edge and crosses the bottom stroke of the `O` in `THÚY VI TÔNG` even though the probe reports `routes=0`.
  - **`p4-01` / `p4-03` Live World Feed:** parenthetical VI relic names remain as expected annotations (`Muted Eaves-Bell Pendant (Ám Hưởn...`, `Ember Fan (Tàn Hỏa Phiến)`), truncated with `...` in narrow feed cards.
  - **`p4-07`, `p4-09`, `p4-11`/`p4-11b`, `p4-12`, `p4-14`, `p4-15`/`p4-15b`:** crisp charts & era shading (`p4-07`), organic Y1380 political splits (`p4-09`), rollback warning clears cleanly with notice toast (`p4-11b`), readable Biography v2 (`p4-12`), New Game preset picker shows live world year footer `World seed 11 · Spring, year 1380 · v1.0.0` (`p4-14`), and high-contrast colorblind legends matching `map_lenses_v2_test.gd` (`p4-15`/`p4-15b`).

## 11. Windows `[preset.1]` Release Export & `release_template` Smoke

- **Stock `[preset.1]` export (`cycle13-export-verify.json`):** `ok=True`, `failures=0`, `files=18029`, `total=2.65 GiB (2709.31 MiB, 2,840,913,396 B)`, `export_wall_s=90.28s`, `stock_exit=1` (`AppBootstrap: profiler script res://tools/perf/world_ticker_profiler.gd is not packaged in this export`)
- **Release smoke (`cycle13-release-smoke.json`):** `build_kind=release_template`, `backend=native`, `smoke_exit=0`, `smoke_wall_s=101.02s`, `smoke_stderr_bytes=0`, `worldgen_s=7.13s`
  - Early `Y1201` `ratings=on`: **`5.68 s/s`**, `tick p99 = 205.128 ms`
  - Early `Y1201` `ratings=off`: **`6.12 s/s`**, `tick p99 = 284.513 ms`
  - **`AC-OG-25`:** `{"contender_entered_season": 6, "contender_entered_strides": 2, "contender_pid": "p57", "observer_40s_wall_s": 7.156000000000001, "observer_seasons_per_s": 5.58, "pass_contender_le_2_strides": true, "pass_overlap_ge_42": true, "pass_throughput_ge_4_5": true, "reference_40s_wall_s": 35.12, "reference_seasons_per_s": 1.1400000000000001, "top50_overlap": 47, "top50_size": 50}`
  - **`Y1400 load`:** `{"meta": {"active_arcs": 70, "events_count": 19033, "items_count": 13744, "living_cultivators": 4996, "memory": {"memory_rss_mb": 2632.42, "memory_static_mb": 0.0, "memory_static_peak_mb": 0.0, "system_physical_mb": 63033.36}, "mode": null, "people_total": 15486, "season": 0, "year": 1400}, "save_dir": "user://cycle13_saves", "save_slot": "gate2_s11_n800", "stats_s": {"max": 0.749, "mean": 0.745, "min": 0.739, "n": 3, "p5": 0.739, "p50": 0.748, "p95": 0.749, "p99": 0.749}, "trials": [{"error": "", "load_s": 0.749, "ok": true, "trial": 1}, {"error": "", "load_s": 0.739, "ok": true, "trial": 2}, {"error": "", "load_s": 0.748, "ok": true, "trial": 3}]}` (trials: `0.749s, 0.739s, 0.748s`)
  - Late `Y1380` `ratings=on`: **`5.2 s/s`**, `tick p99 = 279.995 ms`
  - RSS: `Y1201 = 1396.71 MB` -> `Y1400 = 2632.42 MB`
- Runner note: `Exported temporary [preset.2] SmokeProbe ([preset.1] minus tools/* exclusion, custom_features=headless_qa) into temp dir outside .git; restored export_presets.cfg byte-for-byte immediately after export; ran TenThousandDaos.exe --headless -- --headless-qa=phase4_soak --release-smoke --save-dir user://cycle13_saves --save-slot gate2_s11_n800 --late-save-dir user://cycle13_saves --late-save-slot gate2_s11_n720 (no --path passed). Stock [preset.1] audited in cycle13-export-verify.json with stock_exit=1.`

## 12. Honest Summary of Residual `FAIL` & `CONCERNS` (Why Overall Verdict Is Not `PASS`)

### `FAIL` Rows
1. **43-Suite GdUnit4 (`42/43` PASS, `1/43` FAIL, `0` errors, `2` assertion failures):** `tests/unit/world/test_cycle4_cast_and_sim.gd:446/452` — reproduced in isolation (`ISOLATE_BAD=1`).
2. **Save/Reload Bit-Identity (`78/80` `lvr`, `80/80` `r2r`):** `cycle13-mortal-seed11-200y` failed `save_reload_continue_bit_identical` at `s=500->516` (12 sections divergent at end, 0 at s1) and `s=784->800` (7 sections divergent at end, 0 at s1); `reloaded_vs_reloaded` remained `True` on both.
3. **4-Way Parallel `--god-rollback-soak` (`all_ok=False`, `3/4` sweeps True):** `late_y1380_s11` rejected `decree:bless_bloodline` (and inside `batch_sequence`) plus `story_seed:rise_of_new_dynasty` with `dao_lineage_cap_exceeded`. Conservation gap itself is fixed (`<= 1.26e-07`), and `early_s11/s23/s37` all pass.

### `CONCERNS` Rows
4. **UI Crawl (`truncated_label_count=1425`):** `bare_vi_in_en=0`, `layout=0`, `runtime=0`, `text=0`, `orphan_delta=0` all fixed; `annotated_vi_in_en=511` and `1425` truncated labels remain (top suite: `grand_sim_v2_p4_en_PSEUDO` `383`).
5. **4-Seed `Kendall τ` (`15/16`):** `seed 11 ruins = [6, 42, 128, 128]` (`τ = 0.833`, tied at 128 cap).
6. **7-Column Bio Rel (`31,362` bios):** `ov=0, dup=0, sd=2, swd=0, swsp=0, rem=0, swk=4` (`sd=2` in `standard-seed41` & `mortal-seed11`; `swk=4` across `standard-seed11-200y/400y` & `standard-seed71-200y`).
7. **`AC-OG-30` bands:** `0`-w `[2,8]` **`19/20`** (OOB: `['cycle13-peaceful_dao-seed11-200y']`), `4`-w `[7,14]` **`16/20`** (OOB: `['cycle13-standard-seed11-400y', 'cycle13-standard-seed53-200y', 'cycle13-standard-seed71-200y', 'cycle13-peaceful_dao-seed11-200y']`), `16`-w `[12,28]` **`20/20`** (`84/84`).
8. **Prose `sem=1` & `verbatim_bio_body_reuse=95`:** `cataclysmic_chaos-seed37-200y` `e8709` (`technique_not_forged`); `lint=0`, `bio_vi=0`, `shat_t6=0`, `dup_ruin=0`.
9. **Screenshots (`p4-12b` & Spotlight nit):** `occluded_sect_labels=1 (buildings=1 routes=0)` over `THÚY VI TÔNG` (plus visual amber route crossing bottom stroke of `O`), and duplicate Spotlight realm/sect subtitle on lines 2 & 3.
10. **Release smoke perf & RSS:** `AC-OG-25` passed (`5.58 s/s`) and late throughput passed (`5.2 s/s`), **but** late `tick p99 = 280.0 ms` (`> 250 ms`) and `Y1400 RSS = 2632.42 MB` (`> 2,252.8 MB` / `2.2 GiB`).

## 13. Clean-Checkout Verification Notes

- **Mortal soak recovery note:** The earlier 8-wide contended runner PID `27196` / Godot PID `16748` exited without writing `cycle13-mortal-seed11-200y.json` (temp log stopped at `s=480/800` at `1813.9s`). Re-ran only `cycle13-mortal-seed11-200y` solo uncontended (`rc=0`, `wall=1496.87s`, exact `CODE_HEAD`/`CODE_TREE`/`git_branch`, logged to `cycle13-mortal-seed11-200y.log`). None of the other 19 already-verified soaks or 43 GdUnit4 suites were re-run.
- All tracked reports under `production/qa/evidence/grand-sim-v2/cycle13-reports/` and all 30 PNGs under `production/qa/evidence/grand-sim-v2/` resolve cleanly inside a clean git checkout.
- All 4 native DLLs under `bin/windows/` (`world_core` & `fight_core`, debug & release) are recorded in `cycle13-verification-manifest.json` with SHA-256 + byte size (gitignored per `ADR-0015`).
- `export_presets.cfg` restored byte-for-byte immediately after temporary `[preset.2]` `SmokeProbe` export (`CFG_DIFF_EMPTY=True`), temp export dir deleted (`TEMP_DIR_EXISTS=False`), `POST_PROCS=0`.
