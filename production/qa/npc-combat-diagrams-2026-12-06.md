# QA Verification Report — NPC Combat Formation Diagrams Enabled (`#17` OQ `#6`)

**Date:** `2026-12-06`
**Gate Closed:** `#17` Open Question `#6` (`design/gdd/formations.md`) & `#24` Open Question `#2` (`design/gdd/npc-builds.md`)
**Final Verdict:** **APPROVED (`0 P0 / 0 P1 / 0 P2`)** after 4 independent adversarial review rounds (R1–R4).

---

## 1. Changes Summary

- **`assets/data/crafting_diagrams.json`**:
  - `truong_xa` L1 F4 `node_score`: `[14, 10] -> [11, 6]` (`24 -> 17`; combat stats and `skill_min` `0/1/2/3/4` untouched).
  - `fit_min`: `0.0 -> 16.0`.
  - `npc_use`: `false -> true`.
- **`assets/data/sects_teaching.json`**:
  - Added Grade-0 `ngoai_mon` coverage for all `13` previously uncovered fixed sects (bringing total fixed sect coverage to `50/50`), including `hoa_tinh: luong_nghi + hoi_xuan`.
- **`assets/data/cast_ratings.json`**:
  - Regenerated `1,854` entries (`1,833` cast + `21` beasts).
  - `asset_digest = fc52c75cd34d65ee`, `data_version = e98314b110fe8c6c`.
- **`src/gameplay/build/build_generator.gd`**:
  - `on_stage_up` native C++ fast-path diagram refresh guard (Cap `15/17/2/3`, `reserve_eff_pct`, `ward_efficiency_pct`, per-record `_slot_risk_check` overflow guard, `O(equipped)` `_has_reserved_ward_rec`).
- **Updated Test Suites (`5` suites)**:
  - `cast_ratings_digest_and_census_gate_test.gd`
  - `npc_phase_b4_loadouts_test.gd`
  - `diagram_catalogue_test.gd`
  - `diagrams_test.gd`
  - `session_reads_test.gd`

---

## 2. 3-Seed 5,000-NPC Diversity Census (`101`, `7`, `202`)

| Seed | R0 Max Share | R1 Max Share | R2 Max Share | R3 Max Share | R4 Authored Cast |
|---|---|---|---|---|---|
| `101` | `tam_tai: 0.2300` (`893/3882`, `empty=1348`) | `luong_nghi: 0.1813` (`153/844`) | `truong_xa: 0.1318` (`29/220`) | `luc_hop: 0.1800` (`9/50`) | `3` living authored cast distinct (`mac_quy_khu=quy_giap`, `thoi_khinh_hong=luong_nghi`, `han_tu_nguu=ba_hoa`) |
| `7` | `tam_tai: 0.2293` (`890/3882`, `empty=1372`) | `luong_nghi: 0.1860` (`157/844`) | `luong_nghi: 0.1409` (`31/220`) | `luc_hop: 0.1600` (`8/50`) | — |
| `202` | `tam_tai: 0.2295` (`891/3882`, `empty=1340`) | `luong_nghi: 0.2038` (`172/844`) | `truong_xa: 0.1364` (`30/220`) | `luc_hop: 0.2000` (`10/50`) | — |

- **Gate Result:** `max = 0.2300 <= 0.250` across all `R0..R3` on all `3` seeds (**PASS**).
- **Invariants:** `0` worldgen errors, `0` allocator timeouts, `0` `special`/`manual_only` assignments, `0` dead `art.id` placements, `0` `can_set` violations.

---

## 3. Power Ratings & Elo Shift (`cast_ratings.json`)

- **Coverage & Digest Check:** `1,854 / 1,854` hits (`--check` PASS in `3.96 s`).
- **Clipping:** `0` clipping (`off_bot = 0 / off_top = 0` across `R0..R4`).
- **Median Elo Shift (`Δ median`):**
  - `R0`: `+119.1`
  - `R1`: `+127.6`
  - `R2`: `+199.7`
  - `R3`: `+92.7`
  - `R4`: `-247.0` (`max |Δ median| = 247.0` Elo `<< 1,500` threshold)
- **Apex Ordering:** `mac_quy_khu 113,200.8 > thoi_khinh_hong 109,242.1`.

---

## 4. `WorldTicker` Performance (`world_ticker_profile.gd`)

- **Run Config:** `seed=101, 24s, warmup=4, world=5000, ratings=on`
- **`TOTAL` mean:** **`124.437 ms`** (`<= 150 ms` **PASS**)
- **`TOTAL` p50:** `112.630 ms`
- **`S2_people` mean:** **`27.237 ms`**
- **Worldgen:** `6,839.1 ms`
- **State hash:** `1684190528`

---

## 5. 60-Year Economy & Player Fun (`world_sim.gd` & A/B Combat Matrix)

- **60-Year Conservation (`world_sim.gd`, `seed=101`):**
  - `gap_max_abs = 4.69e-7` (`0 / 240` nonzero seasons)
  - `d_scale_in_band = true` (`[0.5697, 1.8643]`)
  - `living_end = 5,000`, `0` violations
- **A/B Player Combat Win Rates:**
  - `R0`: `75.0% -> 75.0%`
  - `R1`: `10.0% -> 10.0%`
  - `R2`: `46.7% -> 43.3%`
  - `R3`: `28.0% -> 22.0%`
  - `0` early-game difficulty spike.

---

## 6. Automated Tests & Independent Review Trail

- **GdUnit4 Suites:**
  - `118/118` across `14` suites PASS
  - `8/8` (`step13b_and_world_ticker_test.gd --isolate`) PASS
  - Final post-fix verification: `83/83` & `23/23` & `8/8` GdUnit4 PASS
- **Adversarial Review Progression:**
  - **R1:** `1 P0 / 2 P1 / 3 P2` -> fixed
  - **R2:** `0 P0 / 1 P1 / 1 P2` -> fixed
  - **R3:** `0 P0 / 1 P1 / 0 P2` -> fixed
  - **R4:** **`APPROVED (0 P0 / 0 P1 / 0 P2)`**
