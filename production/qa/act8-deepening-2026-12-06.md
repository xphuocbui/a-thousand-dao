# Act VIII: Roots, Laws & Ascension — QA & Merge Report (`2026-12-06`)

**Campaign:** `act8_deepening` (*Vạn Cổ Trường Sinh / Ten Thousand Daos*)
**Verdict:** **PASS (5/5 Strictly-Serial Verification Gates Green · `PASS2_BYTE_DIFFS: 0` · `0` Crashes)**
**Authoritative Merger / QA:** `@act8-merger` (sole writer to `assets/data/`, `tools/`, `tests/`, `production/qa/`)

---

## 1. Before / After Live Metrics (`assets/data/` + `assets/data/l10n/{vi,en}/`)

All merges executed cleanly via `python -I tools/design/world/merge_act8.py --all` (UTF-8 NFC, LF endings, untouched-file isolation — `0` writes to `world_names.json`, `world_place_lore.json`, `zh_CN/`, `combat_effects.json`, `world_history.json`, `items_*`, `cast_ratings.json`, or `assets/audio/`).

| Live Domain | Before Act VIII | Added (Act VIII) | After Act VIII | VI / EN L10n Parity |
|---|---:|---:|---:|---|
| `events_stories.json` — Stories | 304 | **+26** | **330** | `100%` (`1,406` / `1,406` recs) |
| `events_stories.json` — Story Events | 957 | **+119** | **1,076** | `100%` |
| `events_templates.json` — Pulses | 170 | **+24** | **194** | `100%` (`194` / `194` recs) |
| `events_hooks.json` — Hooks | 809 | **+36** | **845** | `100%` (`845` / `845` recs) |
| `quest_templates.json` — Quests | 200 | **+17** | **217** | `100%` (`217` / `217` recs) |
| `world_scripted_events.json` — SWEs | 240 | **+2** (`+6` branches) | **242** | `100%` (`726` / `726` recs) |
| `cast_life_events.json` — Scenarios | 150 | **+4** (`+8` outcomes, `+2` featured cast) | **154** | `100%` (`393` / `393` recs) |
| `npc_dialogue_lines.json` — World-Flag Lines | 290 | **+20** (`wfl_291..310`) | **310** | `100%` (`310` / `310` recs) |

### Key Coverage Jumps
- **Origin-Gated Content (`origin` predicate):** `0 → 18` origin pulses, `0 → 18` origin lifecycle hooks, `6 → 12` origin sagas (pushing into mid-to-late *Trúc Cơ* / *Kết Đan* reckonings), plus `9` origin quests (`qt_a8_01..09`).
- ***Hóa Thần* (Realm 4) Apex Endgame:** Realm 4 story starts lifted `7 → 15` (`+8` sagas), plus `6` pulses, `6` hooks, `8` apex quests (`qt_a8_10..17`), `4` CastLife scenarios (`cl_a8_01..04`), `2` probe-safe SWEs (`swe_a8_01..02`), and `8` world-flag echoes (`wfl_291..298`).
- **Curated Under-Served Dao Ways:** `12` verified uncovered Ways lifted from `0 → 1` dedicated saga each (`the_oath`, `vo_vi`, `chan_gia`, `hoang_tuyen`, `nghi`, `tuong_niem`, `pham_tam`, `co`, `nhan`, `phan_than`, `xa`, `chiem_omen`), plus `12` reactive hooks (`ev_a8h_25..36`) and `12` world-flag echoes (`wfl_299..310`).
- **Structural Diversity (Zero Factory-Line Mold):** Across the 26 sagas: **9×** 3-stage, **10×** 4-stage, **7×** 5-stage play-depths; **14/26** true branching DAGs (up to `7` stage nodes); **16/26** zero-combat sagas (`0` Way-trial gauntlet clones, `0` win-buttons, `mercy_allowed: false` on every non-final cast/named combat).

---

## 2. Complete 26-Saga Catalogue

### Track 1 — `@origins` (`pack_act8_origins.json` · 6 Sagas, 31 Story Events, 18 Pulses, 18 Hooks, 9 Quests)
| ID | Vietnamese / English Title | Origin | Play-Depth / Graph | Combats | Cross-Era `ov_act8_*` Wiring |
|---|---|---|---|---:|---|
| `story_a8o_01` | Mạch Hoang Không Sổ / The Unregistered Vein | `tan_tu` | 5 / 7-node fork | 1 | Sets `ov_act8_unregistered_vein_pact` (+ `ov_a8o_*`) |
| `story_a8o_02` | Ấn Giả Lò Đan / The Counterfeit Assay | `tan_tu` | 3 / linear | 1 | Rogue market assay reckoning (`khau_bach_thu` intact) |
| `story_a8o_03` | Hai Nét Bút Phong Lâm / Two Hands in Phong Lâm | `gia_toc` | 4 / 6-node fork | 0 | Sets `ov_act8_clan_ledger_secret` (+ `ov_a8o_*`) |
| `story_a8o_04` | Khế Ước Đổi Họ / The Surname Indenture | `gia_toc` | 4 / linear | 0 | Clan bloodline/marriage ledger (`Tưởng` house) |
| `story_a8o_05` | Vết Dũa Quả Cân Đông Chí / The Filed Solstice Weight | `tong_mon` | 4 / 6-node fork | 0 | Sets `ov_act8_sect_seal_complicity` (+ `ov_a8o_*`) |
| `story_a8o_06` | Phong Tỏa Mỏ Linh Thạch / The Quarantined Mine | `tong_mon` | 5 / linear | 2 | Inter-sect border-shaft audit (`Phượng Minh Cung`) |

### Track 2 — `@hoa-than` (`pack_act8_hoa_than.json` · 8 Sagas, 33 Story Events, 6 Pulses, 6 Hooks, 8 Quests, 4 CastLife, 2 SWEs, 8 WFLs)
| ID | Vietnamese / English Title | Realm | Play-Depth / Graph | Combats | Cross-Era `ov_act8_*` Wiring |
|---|---|---|---|---:|---|
| `story_a8h_01` | Mạch Cạn Ba Tấc / Three Inches Shallower | R4 | 3 / 4-node fork | 0 | Sets `ov_act8_yuan_qi_fissure`; echoes `unregistered_vein_pact` |
| `story_a8h_02` | Bình Uống Lôi Kiếp / The Vessel That Drank Heaven | R4 | 4 / 5-node fork | 1 | Sets `ov_act8_tribulation_vessel_truth` (`Quy Khư Bình` / `Thương Tang Kính`) |
| `story_a8h_03` | Chín Tầng Không Sơn / Nine Layers of the Empty Mountain | R4 | 3 / linear | 0 | Ancient recluse & Cao Đan Hà tribulation pill workaround |
| `story_a8h_04` | Vòng Đá Dưới Tro Xám / Stone Rings Beneath the Grey | R4 | 3 / 4-node fork | 1 | Fallen-sect Dao-Law scar & `khau_bach_thu` stone rings |
| `story_a8h_05` | Ba Mươi Khế Ước Mùa Thu / Thirty Contracts Before Autumn | R4 | 4 / 5-node fork | 0 | Great Sect tributary politics; echoes `clan_ledger_secret` |
| `story_a8h_06` | Tờ Giấy Mực Đỏ Ở Chúc Dung Khẩu / Red Ink at the Ash Seat | R4 | 3 / linear | 0 | Three-cornered `Thính Vũ Lâu` / `Băng Tâm Các` / `Phượng Minh Cung` escrow |
| `story_a8h_07` | Sao Bắc Đẩu Tắt Dưới Hồ Gương / The Pole Star Out in the Mirror Lake | R4 | 4 / linear | 1 | Thẩm Bắc Thần's 1188 Pole Star & recut `650` brass ring; echoes `sect_seal_complicity` |
| `story_a8h_08` | Lớp Sóng Thứ Mười Lăm / The Fifteenth Layer of the Wave | R4 | 5 / linear | 0 | Sets `ov_act8_ascension_choice` (*Phi Thăng* vs remaining); echoes `oath_and_heart_mark` |

### Track 3 — `@dao-ways` (`pack_act8_dao_ways.json` · 12 Sagas, 55 Story Events, 12 Hooks, 12 WFLs)
| ID | Vietnamese / English Title | Dao Way (Category) | Play-Depth / Graph | Combats | Cross-Era `ov_act8_*` Wiring |
|---|---|---|---|---:|---|
| `story_a8w_01` | Khế Ước Bãi Len Mùa Thu / The Wool-Road Surety | `the_oath` (Rules) | 4 / 5-node fork | 0 | Sets `ov_act8_oath_and_heart_mark`; echoes `unregistered_vein_pact` |
| `story_a8w_02` | Cửa Cống Đêm Mưa Lũ / The Sluice at High Water | `vo_vi` (Rules) | 3 / linear | 0 | Echoes `yuan_qi_fissure` / `sect_seal_complicity` |
| `story_a8w_03` | Bức Thư Cửa Đóng Năm Mươi Năm / Fifty Years of the Shut Gate | `chan_gia` (Rules) | 5 / 6-node fork | 0 | Echoes `clan_ledger_secret` / `tribulation_vessel_truth` |
| `story_a8w_04` | Sổ Khí Của Người Đã Khuất / The Ledger of Last Breaths | `hoang_tuyen` (Soul) | 5 / 6-node fork | 1 | Sets `ov_act8_yellow_springs_ledger` (+ `ov_a8w_*`) |
| `story_a8w_05` | Án Sổ Năm Tám Trăm Lẻ Ba / The Unopened 803 Garrison Rolls | `nghi` (Soul) | 4 / 5-node fork | 0 | Echoes `tribulation_vessel_truth` |
| `story_a8w_06` | Bộ Chuông Cửu Thiều Nứt Giả / The Bell-Set of Vân Môn | `tuong_niem` (Soul) | 3 / linear | 0 | Echoes `clan_ledger_secret` / `ascension_choice` |
| `story_a8w_07` | Lưỡi Châm Xanh Dưới Gốc Hạnh / Blue Lips Under the Apricot Tree | `pham_tam` (Life) | 4 / 5-node fork | 0 | Sets `ov_act8_oath_and_heart_mark`; echoes `ascension_choice` |
| `story_a8w_08` | Tiếng Sáo Qua Cửa Đá / The Flute Behind Sealed Stone | `co` (Life) | 3 / linear | 0 | Echoes `unregistered_vein_pact` / `ascension_choice` |
| `story_a8w_09` | Án Sổ Trong Thạp Gạo Tòa Cầu / The Ledger in the Court Rice Jar | `nhan` (Defense) | 4 / linear | 1 | Echoes `sect_seal_complicity` (`Thạch Kiều Thành`) |
| `story_a8w_10` | Bóng Đứng Ngoài Trận Pháp / The Mirror That Refused Recall | `phan_than` (Companion) | 5 / 6-node fork | 2 | Sets `ov_act8_oath_and_heart_mark` |
| `story_a8w_11` | Mũi Tên Ngoài Tầm Tiếng Nói / Beyond Earshot of the Last Word | `xa` (Arms) | 3 / linear | 2 | Moral line-of-fire archery crucible |
| `story_a8w_12` | Quẻ Đổi Hướng Hải Đồ Cũ / The Omen on the 1196 Sea Chart | `chiem_omen` (Arts) | 5 / 6-node fork | 0 | Echoes `yuan_qi_fissure` (`Triều Âm Thành`) |

---

## 3. Wave 1 & Wave 2 Critic + Lore Catch Trail (Resolved Pre-Merge)

Every track cleared **9/9** independent reviewer sign-offs (`@lore-advisor`, `@literary-critic-1`, `@literary-critic-2`) across both Outline Gate (Wave 1) and Full Bilingual JSON Gate (Wave 2):

1. **Wave 1 Cross-Track Collision Prevention (`@dao-ways`):** All three reviewers caught 3 exact canon-plot collisions in `OUTLINE_DAO_WAYS.md` (`06` `nhiep_tan_sa` red-ink twin of `story_a8h_06`, `12` `tham_bac_than` `650` ring twin of `story_a8h_07`, `09` Song Kiều bridge / 1199 weight overlap with `story_a8o_04`/`05`). Pivoted cleanly before any JSON was authored onto zero-overlap live canon (`lieu_thinh_kim` Cửu Thiều bells, `tham_trung_binh` Thạch Kiều Bridge Court rice jar, `luan_hai_yen` / `chu_tinh_khu` 1196 Rudder-star sea chart).
2. **Wave 1 Internal Deduplication & Canon Safety (`@origins`, `@hoa-than`):** Replaced 3 duplicate pulse/quest pairs in `@origins` (`ev_a8p_07`/`08`/`18`), enforced `Vương gia` playable-clan safety in `story_a8o_03`, relocated `story_a8o_04` creditor to local `Tưởng` house, fixed `on_season_tick → on_season_start` in `ev_a8h_20`/`23`, and widened `check_act8_packs.py` to validate **play-depth (`3..5`, `<= 8` DAG nodes)** instead of raw node count so true branching DAGs pass cleanly.
3. **Wave 2 Canon & Engine-Logic Fixes:**
   - `@hoa-than`: Corrected `story_a8h_06` `"the Tower"` vault attribution from Băng Tâm Các to **`Thính Vũ Lâu`** (three-cornered escrow swap); added real mechanical cost (`khi_huyet_loss_pct: 18` + `sect_standing: -10`) to `st_a8h_08_5` C3 so all 3 finale endings carry irreversible weight; fixed EN dangling participle and `"Thính Vũ Lâu"` full-name parity; fixed `dao.json` `way_categories` loader in `check_act8_packs.py`.
   - `@origins`: Corrected `Phượng Minh Tông → Phượng Minh Cung` and `trộm linh căn → trộm linh mạch`; removed modern loanword `axit` in VI and neutralized player gender pronouns across 6 events; eliminated a 1-choice corridor on `st_a8o_05_3b`; moved `var_add` out of `always` into `success.effects` on `st_a8o_01_3a` / `02_2`; added concrete failure bites on `ev_a8p_06` / `17`.
   - `@dao-ways`: Moved victory outcome flags and `dao_glimpse` out of `always` into `success.effects` across 5 climax combat choices (`st_a8w_09_s4`, `10_s5_recall`, `11_s3`) so losing climax combat never stamps victory into world history; tightened fail-bites on `05_s3_ridge` / `09_s3`; aligned `ev_a8h_36` C1 VI stone count (`mười linh thạch`) and EN diction (`Oil-lamp glow`, `fortune`).

### 3.1 Independent Adversarial Review Round #1 (R1–R3) Hardening Trail (Lanes H1–H5)

Post-merge adversarial review across engine semantics, condition/effect contracts, and cross-pack continuity surfaced four hardening lanes (H1–H4) followed by serial re-merge and full 5-gate re-verification (H5):

1. **H1 — Engine, Validator & Live Regression Suite (`src/gameplay/events/event_validator.gd`, `tools/design/world/check_act8_packs.py`, `tests/unit/events/act8_deepening_test.gd`, `CROSSLINK_CONTRACT.json`):**
   - Preserved explicit `linh_thach.sect` inside `EventValidator._effects` so sect-treasury flows resolve cleanly via `EventResolver._money_holder` even when the player has no sect and the current place has no holder.
   - Documented all branch-specific `ov_a8*` outcome sub-flags and sub-flag gating policy in `CROSSLINK_CONTRACT.json`.
   - Upgraded `check_act8_packs.py` with bounded stateful `(stage, vars, flags)` BFS reachability, `person_alive` guard checks for `scopes.other` / mandatory `cast_key` NPCs, cross-pack Act VIII world-flag producer integrity (`ov_act8_*` and `ov_a8*`), `has_flag` `value: false` rejection, explicit-sect and anti-snowclone checks, plus self-test coverage.
   - Upgraded `tests/unit/events/act8_deepening_test.gd` from `4 → 7` test cases with 3 live engine tests: `EventValidator.normalize` across all `179` Act VIII events, `EventConditions.evaluate` `"not" + "has_flag"` negation (`st_a8h_02_3a`, `st_a8h_05_4a`, `st_a8h_06_3`), and `EventResolver._money_holder` explicit-sect + fallback chain (H5 aligned Fallback 3/4 to `pl.sect_id` and absent-key `pl.holder`).
2. **H2 — `@origins` Hardening (`pack_act8_origins.json`):** Added `person_alive` guards (`+11`), explicit `linh_thach.sect` wiring, `not`/`any` condition hardening, and `ov_a8o_*` sub-flag / branch-state synchronization across origin sagas, pulses, and hooks.
3. **H3 — `@hoa-than` Hardening (`pack_act8_hoa_than.json`):** Replaced all 3 invalid `has_flag` `value: false` leaves (`st_a8h_02_3a`, `st_a8h_05_4a`, `st_a8h_06_3`) with native `{"type": "not", "item": {"type": "has_flag", ...}}`, added `person_alive` guards (`+3`), and hardened `ov_a8h_*` sub-flag wiring and consequence costs across endgame sagas, SWEs, CastLife, and WFLs.
4. **H4 — `@dao-ways` Hardening (`pack_act8_dao_ways.json`):** Added explicit `linh_thach.sect` targets (`+7`), `ov_a8w_*` sub-flag wiring, `dao_glimpse`/`tie_add`/negation fixes, and verified all 12 Dao Way sagas under stateful BFS and live `EventValidator.normalize`.
5. **H5 — Serial Re-Merge & 5-Gate Re-Verification:** Executed two-pass idempotent re-merge (`PASS2_BYTE_DIFFS: 0`, `check_act8_packs.py --all --allow-remerge`: `packs=3 errors=0 warnings=0`) and re-ran all 5 verification gates strictly serially to `100%` green.

### 3.2 Independent Adversarial Review Round #2 Hardening Trail (Lanes R2F1–R2F5)

A second independent adversarial review tightened check-choice reward gating, zero-purse NPC payouts, effect/scope schemas, stateful stage-condition reachability, and bilingual prose guards across four parallel hardening lanes (R2F1–R2F4) followed by serial re-merge and full 5-gate re-verification (R2F5):

1. **R2F1 — Validator & Live Regression Suite (`tools/design/world/check_act8_packs.py`, `tests/unit/events/act8_deepening_test.gd`):**
   - Expanded `check_act8_packs.py --self-test` to **82 contract checks** (`4` positive incl. branching DAG + R1/R2 hardening + `78` negative/track/remerge checks): added `CHECK_ALWAYS_POSITIVE_REWARD` (forbids positive rewards in `always` of `combat`/`stat` checks while permitting genuine costs/penalties), `LINH_THACH_NEW_NPC_EMPTY_PURSE` & stricter `LINH_THACH_SOURCE_RESOLVABLE` (rejects `other_purse`/`victim` on `mode: "new"` or beast NPCs and requires explicit `sect` or guaranteed `has_sect` context rather than `story.scopes.sect` alone), `FX_VAR_ADD_DELTA_KEY`, `FX_TIE_HOLDER` (`player` | `npc`), `STORY_SCOPE_MODE`, stateful BFS evaluation of `stage.conditions` (`STORY_UNREACHABLE_STAGE`), plus Glossary C1 / modernism / silver-currency prose guards.
   - Upgraded `tests/unit/events/act8_deepening_test.gd` Test #5 to enforce zero dropped/unknown/stripped `EventValidator.normalize` warnings, zero positive rewards in `always` on `combat`/`stat` checks, valid `tie_add.holder` (`player` | `npc`), and zero `other_purse`/`victim` targeting `mode: "new"` NPCs across all `179` live Act VIII events.
2. **R2F2 (`pack_act8_origins.json`), R2F3 (`pack_act8_hoa_than.json`), R2F4 (`pack_act8_dao_ways.json`) — Parallel Pack Hardening:**
   - Remediated all Round-2 findings across `@origins`, `@hoa-than`, and `@dao-ways` (updating stories, pulses, hooks, quests, and VI/EN L10n overlays): moved positive check-choice rewards out of `always` into `success.effects`, fixed zero-purse `other_purse`/`victim` and explicit `linh_thach.sect` targets, enforced `var_add.amount` / `tie_add.holder` / `stage.conditions` reachability, and cleared all Glossary C1 and modernism checks (`packs=3 errors=0 warnings=0`).
3. **R2F5 — Serial Re-Merge, 5-Gate Verification & QA Report Sync:**
   - Executed two-pass idempotent re-merge (`merge_act8.py --all --allow-remerge`: Pass 1 wrote `12` modified live files across stories/templates/hooks/quests + VI/EN L10n; Pass 2 wrote `0` files, `PASS2_BYTE_DIFFS: 0`; `check_act8_packs.py --all --allow-remerge`: `packs=3 errors=0 warnings=0`; `--self-test`: `82/82` PASS) and re-ran all 5 verification gates strictly serially to `100%` green.

### 3.3 Round #3 Prose Sweep (`R3F1`)

Pure strings-only sweep across `pack_act8_{origins,hoa_than,dao_ways}.json` (zero mechanics, condition, effect, flag, or graph changes) resolving all `15` P1 + `4` P2 findings from Round-3 Review R3-3 (`7` remaining gendered pronouns on unsexed dynamic NPCs, `8` residual modernisms, and `4` P2 diction/lock-hint entity polishes), followed by strictly-serial two-pass re-merge (`merge_act8.py --all --allow-remerge`: Pass 1 wrote `10` modified live files across stories/templates/hooks-EN/quests; Pass 2 wrote `0` files, `PASS2_BYTE_DIFFS: 0`), validator (`check_act8_packs.py --all --allow-remerge`: `packs=3 errors=0 warnings=0`), L10n CI (`run_l10n_ci.py`: `exit 0`, `violations=0`, `K_collision=0`), and GdUnit4 targeted re-verify (`run-tests-balanced.py --jobs 8 tests/unit/events/act8_deepening_test.gd tests/unit/l10n tests/unit/quests`: `exit 0`, `55/55` cases PASS across `12` units, `0` failures).

### 3.4 Round #4 Final Polish Sweep (`R4F1`)

Pure strings-only final sweep across `pack_act8_{origins,hoa_than,dao_ways}.json` (zero mechanical, condition, effect, flag, or graph changes; R3-1 & R3-2 `APPROVED` verdicts intact) resolving all `2` P1 + `3` P2 findings from Final Re-Review R4-3 plus a full cross-pack grep-to-zero sweep (`0` remaining hits for `calibrat`, `pressure`, `tụt áp`, `sụt áp`, or `áp lực` across all 3 packs):
- `pack_act8_hoa_than.json`: Rewrote `qt_a8_10.offer_text[0..1]` VI/EN (`P1-1`), aligned `st_a8h_01_3b.text` EN to `pill furnaces` (`P2-3`), and replaced residual `áp lực`/`pressure` terms across `ev_a8p_22`, `st_a8h_01_2`, `st_a8h_01_3a`, `st_a8h_01_3b`, and `st_a8h_02_1`.
- `pack_act8_origins.json`: Neutralized dynamic-NPC gender leaks in `ev_a8h_10.choices[0].label` EN (`a weaker root`, 77 chars) and `story_a8o_02` (`st_a8o_02_2`/`02_3` VI base + `l10n_vi`: `ba kẻ tán tu già`) (`P1-2`), replaced all `6` `calibration` occurrences in `story_a8o_05` EN with `weight-assay` / `assay slip` / `scale-proofing` (`P2-1`), and cleared residual `áp lực`/`pressure` in `ev_a8h_01` and `ev_a8h_12`.
- `pack_act8_dao_ways.json`: Replaced `calibrating` → `truing` in `st_a8w_10_s1.choices[0].failure.text` EN (`P2-2`), and cleared residual `áp lực`/`pressure` across `st_a8w_01_s3_collect`, `st_a8w_05_s1`, `st_a8w_05_s3_audit`, and `st_a8w_10_s5_recall`.
- Strictly-serial verification: `check_act8_packs.py --all --allow-remerge` → **`packs=3 errors=0 warnings=0`**; two-pass `merge_act8.py --all --allow-remerge` → Pass 1 wrote `11` modified live files (`events_stories`, `events_templates` base+VI, `events_hooks`, `quest_templates`), Pass 2 wrote `0` files (**`PASS2_BYTE_DIFFS: 0`**); `run_l10n_ci.py` → **`exit 0`, `violations=0`, `K_collision=0`** (`13s`); `run-tests-balanced.py --jobs 8 tests/unit/events/act8_deepening_test.gd tests/unit/l10n tests/unit/quests` → **`exit 0`, `55/55` cases PASS across `12` units, `0` failures** (`20.2s` wall).

---

## 4. Five Strictly-Serial Verification Gates — Telemetry

| Gate | Command / Scope | Verdict | Exact Telemetry |
|---|---|---|---|
| **Two-Pass Merge** | `merge_act8.py --all --allow-remerge` (Pass 1 & Pass 2) → `check_act8_packs.py --all --allow-remerge` | **PASS** | `packs=3, errors=0, warnings=0` (`--self-test`: `82/82` PASS); **12 modified live files written** on Pass 1 (`events_stories`, `events_templates`, `events_hooks`, `quest_templates` + VI/EN L10n; SWEs/WFLs/CastLife byte-identical to R1); **`0` files written / `PASS2_BYTE_DIFFS: 0`** on Pass 2. |
| **Gate 1 — Headless Import** | `Godot_v4.7.1-stable_win64_console.exe --headless --path . --import --quit` | **PASS** | `exit 0` (`18.7s`); clean project scan & class registration. |
| **Gate 2 — L10n CI** | `python -I tools/l10n/run_l10n_ci.py` | **PASS** | `exit 0` (`12.7s`) · **`violations=0`**, **`K_collision=0`**, `C_ui(vi/en)=1.0000/1.0000` (`3,826` keys), `C_data_P0(vi/en)=1.0000/1.0000` (`13,067` recs), `C_data_P1(vi/en)=1.0000/1.0000` (`7,064` recs), `world_history_bare_hv=0/1011`, `data_bin_l10n_bytes=0`, `preset1_ok=True`, `G_tofu=0`, `H_ratio=[1.4375,1.5000]`, `bbox_clips=0`. |
| **Gate 3 — GdUnit4 Balanced Suite** | `python -I tools/run-tests-balanced.py --jobs 8 tests/unit/events tests/unit/quests tests/unit/interaction tests/unit/l10n tests/unit/session/guidance_phase_b1_test.gd tests/unit/session/session_reads_test.gd` | **PASS** | `exit 0` (`63.8s` runner / `63.9s` wall, 7 buckets) · **`221/221` cases PASS across `24` units** (`0` failures, `0` errors), including all `7/7` cases in upgraded `act8_deepening_test.gd`, `act7_content_and_combat_events_test.gd`, `act7_review_fixes_test.gd`, `special_branch_choices_test.gd`, `event_data_conditions_test.gd`, `interaction_data_voice_test.gd`, `dialogue_voice_multi_locale_test.gd`, `guidance_phase_b1_test.gd`, `session_reads_test.gd`. |
| **Gate 4 — 150-Year Live Probe** | `probe_act7_150y.gd --seed 101` (`1200 → 1350`) | **PASS** | **`PROBE VERDICT: PASS`** (`exit 0`, `121.4s` sim / `127.0s` wall) · **`scripted_events`: `242/242` fired** (`0` missed, `0` skipped_dead, `0` skipped_no_branch — both `swe_a8_01` & `swe_a8_02` fired cleanly) · `cast_life`: `100/154` distinct (`138` fires, `0` token errors) · `world_flag_lines`: `310/310` VI/EN ok (`0` errors, `119` live active at 1350) · `macro`: `d_scale_in_band=true` (`0.571..1.74`), `great_sects_active=7/7`, `money_gap_max_abs=6.18e-7` (`rel=1.22e-13`), `s1_y1260_ok=true`, `timed_arrivals=16/16`. |
| **Gate 5a — 60-Year Macro Sim** | `world_sim.gd --seed 101 --years 60` (`production/qa/evidence/world-economy/sim-101.md`) | **PASS** | `exit 0` (`78.8s`, `250 ms/season` avg) · **`Formula H |gap| == 0`: `240/240` seasons** (`max |gap|=4.78e-7`) · `AC-RE-37`: ΔM/M `[-1.25%, 4.10%]` (`0` violations) · `AC-RE-51`: `d_scale` `0.571..1.741` (`in [0.5,3.0]: true`) · `AC-RE-59..61`: max hoard `0.812` (`0/70` violations), `living min 4999` · `AC-MK-15`: `pool min cover=2.34s` (`<2s=0`), `pawn breaches=0` · `7/7` Great Sects active & thriving. |
| **Gate 5b — 3-Origin Live Autoplay** | `autoplay.gd --seeds 101 --origins tan_tu,gia_toc,tong_mon --ratings off` | **PASS** | **`3/3` lives clean (`exit 0`, `1,205s` sim / `1,210.9s` wall, `0` crashes, `0` script errors)** · **`1,717` live player events resolved** across `1,336` simulated years: `tan_tu` died age `120` (*Luyện Khí Đại viên mãn*, `160` ev, `5` mercies, `max LT 67`); `gia_toc` died age `1,016` (*Nguyên Anh Đại viên mãn*, `1,322` ev, `159` mercies, `max LT 198,258`); `tong_mon` died age `200` (*Trúc Cơ Đại viên mãn*, `235` ev, `4` mercies, `max LT 1,259`). |

---

## 5. SHA-256 Manifest (21 Modified Live Data & L10n Files)

| SHA-256 | File |
|---|---|
| `8c5ae1897622451384456caa4a0a03faadb9479956cbe1bc88c70479cc67eb42` | `assets/data/events_stories.json` |
| `2e24b179ff343a27098c826362fb1375a520878dfb25d03aa541f719e04d3318` | `assets/data/l10n/vi/events_stories.json` |
| `060c0d70192adb62678dfd3d118a641ea7bf733466c631288a45063b4596d3ef` | `assets/data/l10n/en/events_stories.json` |
| `9379d8a29654a5a15b3a894cf5123d5fa65ac98cc3773c8ff09c9dc0f8c75ee0` | `assets/data/events_templates.json` |
| `e922a6b3a3dda10eb0bac350cec9173c7c4b02fc79f918ce1eff936199973ee4` | `assets/data/l10n/vi/events_templates.json` |
| `2864d39e3dea8f88481db6b3e7f88a3d058c1f3096bcad9a4514c42b40f13c6b` | `assets/data/l10n/en/events_templates.json` |
| `d178df06c186324f0b6da682b8ab7485e9cf40b6b1f0549e0a74d2f8b729507a` | `assets/data/events_hooks.json` |
| `4f5f8f58b4c9c7307bfccebf1dcaa5f258849e343f7d8b8e4844ec4cf40b0429` | `assets/data/l10n/vi/events_hooks.json` |
| `bf1e74bc6981a2b339260d3e5463cc144a48e326ca9f11a468cd7fecfd968351` | `assets/data/l10n/en/events_hooks.json` |
| `683ae254fd0d3dffed90fa5e3dc4358a45a034775d1e723bd35ce180058fccc5` | `assets/data/quest_templates.json` |
| `ab7fde16fdfdc54556f9b6b4100b6a0dcda68fd31a0f73f414c4e2db41fcec47` | `assets/data/l10n/vi/quest_templates.json` |
| `64c7f6645609eab6edad608d8f503901219e95ac48b9b14123fafcd433c8f5ba` | `assets/data/l10n/en/quest_templates.json` |
| `9fc9aa89722728f3fc32d55f97d520a0e92bda547886e94c6e9cad88bc8c83f3` | `assets/data/world_scripted_events.json` |
| `49277c94b02c5aae248012de392335255a44c5aa623a7a144ac73b13d30f5c2b` | `assets/data/l10n/vi/world_scripted_events.json` |
| `e4d9a6835a58bb9a1a146bf435c74fdc42bc2e5bed0e9eee4c6fd22d77b7070c` | `assets/data/l10n/en/world_scripted_events.json` |
| `418df15248fa648947373ad09a9187c39028fca5d7b4acafced0079c4e8b21ed` | `assets/data/npc_dialogue_lines.json` |
| `8652f6819684352a6ee1c2804bd863bafc64b314c3fc65b667c6b95c39d2e9c4` | `assets/data/l10n/vi/npc_dialogue_lines.json` |
| `27e7bd53ef12f7d56e9e2fa8eafbac6c35eb86d90facc614316e5fbad06b51dd` | `assets/data/l10n/en/npc_dialogue_lines.json` |
| `a251a64cbfb21075f92fd9be8788bed3451e153a78fbe496f194f88f1e8d58f4` | `assets/data/cast_life_events.json` |
| `e78250fb9df29e040f79ac4d4efcc66aba6616f4279f86a822bcc6843936b9b4` | `assets/data/l10n/vi/cast_life_events.json` |
| `1b93e44e392491d86b55959963e4a92bd7eaf312ea2befc82851504698e57bed` | `assets/data/l10n/en/cast_life_events.json` |

---

## 6. Exact Selective Commit Scope (Do NOT Touch Parallel-Thread Files)

**Include ONLY:**
- `src/gameplay/events/event_validator.gd`
- `design/world/depth/act8_deepening/` (schema, lore brief, crosslink contract, rubrics, 3 outlines, 3 staging packs)
- `tools/design/world/check_act8_packs.py`
- `tools/design/world/merge_act8.py`
- `tests/unit/events/act8_deepening_test.gd`
- `tests/unit/events/act8_deepening_test.gd.uid`
- `production/qa/act8-deepening-2026-12-06.md`
- The 21 live data & L10n files listed in Section 5 above (note: in a shared checkout containing uncommitted Act VII deltas in those same 21 JSON files, commit selectively with Act VII or per coordinator instruction).

**Strictly EXCLUDE (untouched by Act VIII):**
- `src/ui/greybox/map_screen.gd`, `assets/data/combat_effects.json`, `assets/data/world_history.json`, `assets/data/items_named.json`, `assets/data/items_cong_phap.json`, `assets/data/cast_ratings.json`, `assets/audio/`, `assets/data/l10n/zh_CN/`, `design/world/depth/act7_2026_12_06/`, `assets/data/world_names.json`, `assets/data/world_place_lore.json`, `assets/data/l10n/{vi,en}/world_place_lore.json`.
