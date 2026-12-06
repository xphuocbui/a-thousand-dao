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

---

## 4. Five Strictly-Serial Verification Gates — Telemetry

| Gate | Command / Scope | Verdict | Exact Telemetry |
|---|---|---|---|
| **Two-Pass Merge** | `check_act8_packs.py --all` → `merge_act8.py --all` → `merge_act8.py --all --allow-remerge` → `check_act8_packs.py --all --allow-remerge` | **PASS** | `packs=3, errors=0, warnings=0`; **21 live files written** on Pass 1; **`0` files written / `PASS2_BYTE_DIFFS: 0`** on Pass 2; `0/0` remerge check. |
| **Gate 1 — Headless Import** | `Godot_v4.7.1-stable_win64_console.exe --headless --path . --import --quit` | **PASS** | `exit 0` (`20s`); generated `tests/unit/events/act8_deepening_test.gd.uid`. |
| **Gate 2 — L10n CI** | `python -I tools/l10n/run_l10n_ci.py` | **PASS** | `exit 0` (`13s`) · **`violations=0`**, **`K_collision=0`**, `C_ui(vi/en)=1.0000/1.0000` (`3,826` keys), `C_data_P0(vi/en)=1.0000/1.0000` (`13,067` recs), `C_data_P1(vi/en)=1.0000/1.0000` (`7,064` recs), `world_history_bare_hv=0/1011`, `G_tofu=0`, `bbox_clips=0`. |
| **Gate 3 — GdUnit4 Balanced Suite** | `python -I tools/run-tests-balanced.py --jobs 8 tests/unit/events/ tests/unit/quests/ tests/unit/interaction/ tests/unit/l10n/ tests/unit/session/guidance_phase_b1_test.gd tests/unit/session/session_reads_test.gd` | **PASS** | `exit 0` (`72.2s` wall, 7 buckets) · **`218/218` cases PASS across `24` units** (`0` failures, `0` errors), including `act8_deepening_test.gd`, `act7_content_and_combat_events_test.gd`, `act7_review_fixes_test.gd`, `special_branch_choices_test.gd`, `event_data_conditions_test.gd`, `interaction_data_voice_test.gd`, `dialogue_voice_multi_locale_test.gd`, `guidance_phase_b1_test.gd`, `session_reads_test.gd`. |
| **Gate 4 — 150-Year Live Probe** | `probe_act7_150y.gd --seed 101` (`1200 → 1350`) | **PASS** | **`PROBE VERDICT: PASS`** (`exit 0`, `128.4s`) · **`scripted_events`: `242/242` fired** (`0` missed, `0` skipped_dead, `0` skipped_no_branch — both `swe_a8_01` & `swe_a8_02` fired cleanly) · `cast_life`: `100/154` distinct (`138` fires, `0` token errors) · `world_flag_lines`: `310/310` VI/EN ok (`0` errors, `119` live active at 1350) · `macro`: `d_scale_in_band=true` (`0.571..1.74`), `great_sects_active=7/7`, `money_gap_max_abs=6.18e-7`, `s1_y1260_ok=true`, `timed_arrivals=16/16`. |
| **Gate 5a — 60-Year Macro Sim** | `world_sim.gd --seed 101 --years 60` (`production/qa/evidence/world-economy/sim-101.md`) | **PASS** | `exit 0` (`84s`, `267 ms/season` avg) · **`Formula H |gap| == 0`: `240/240` seasons** (`max |gap|=4.78e-7`) · `AC-RE-37`: ΔM/M `[-1.25%, 4.10%]` (`0` violations) · `AC-RE-51`: `d_scale` `0.571..1.741` (`in [0.5,3.0]: true`) · `AC-RE-59..61`: max hoard `0.812` (`0/70` violations), `living min 4999` · `AC-MK-15`: `pool min cover=2.34s` (`<2s=0`), `pawn breaches=0` · `7/7` Great Sects active & thriving. |
| **Gate 5b — 3-Origin Live Autoplay** | `autoplay.gd --seeds 101 --origins tan_tu,gia_toc,tong_mon --ratings off` | **PASS** | **`3/3` lives clean (`exit 0`, `0` crashes, `0` script errors)** · **`2,091` live player events resolved** across `1,716` simulated years: `tan_tu` died age `500` (*Kết Đan Đại viên mãn*, `641` ev, `28` mercies, `max LT 30,831`); `gia_toc` died age `1,016` (*Nguyên Anh Đại viên mãn*, `4` *Hóa Thần* attempts, `1,215` ev, `145` mercies, `max LT 147,174`); `tong_mon` died age `200` (*Trúc Cơ Đại viên mãn*, `235` ev, `4` mercies, `max LT 1,259`). |

---

## 5. SHA-256 Manifest (21 Modified Live Data & L10n Files)

| SHA-256 | File |
|---|---|
| `9c5c6eec12dfd1a19192a95b43b7bd25f8128aebe5f3ef7b23c8f974d957b614` | `assets/data/events_stories.json` |
| `7b6b6c590c6da409334a67fde1f2d3dacfeed8a63e101454a93faa72f68bde44` | `assets/data/l10n/vi/events_stories.json` |
| `d0262a47c41390ae7afb04a9f150e48336192f9b34299e45b0a6fd2184f0c88f` | `assets/data/l10n/en/events_stories.json` |
| `d4b4558f5fbc7b5baa30859b1b0c1e8dda6984573e0671504084305d07660838` | `assets/data/events_templates.json` |
| `ea5f3421a6f60a710fbf9a6f2e10eb4eab24e43b585082477c719877a169b528` | `assets/data/l10n/vi/events_templates.json` |
| `3e94c801ddb03bb566f14f8a1b252d46a4b411e1fb62c3f983a51813f43dc731` | `assets/data/l10n/en/events_templates.json` |
| `953d44843d29b63bb898ae1531d12249f136edd6102167db3ab3eceedea9d702` | `assets/data/events_hooks.json` |
| `fddf7badb18095ee00fd1b01762fc7c0dd2e44acfc946bbac41ccad66ad5018d` | `assets/data/l10n/vi/events_hooks.json` |
| `76833bca0966ff941aea287e1517b5e5dc02931a74fefca1fb051c1b5a14ff9e` | `assets/data/l10n/en/events_hooks.json` |
| `a91e31bb857ef2f4c4bea544e14f049dddc2d898f8728a085279e37de7e05579` | `assets/data/quest_templates.json` |
| `5216e8a9ed9e2fc62b463aab389c1294b52ba1ff931807dee45d9a40f1264473` | `assets/data/l10n/vi/quest_templates.json` |
| `afab1224b34f76d1aa777feb800f7f664e62eddf513255aa52e06c86b390dec8` | `assets/data/l10n/en/quest_templates.json` |
| `345fa04b316b950acf2124fc96089f0331874704ca9839aaece00bf1b493907e` | `assets/data/world_scripted_events.json` |
| `d07ca815d8c248ffcfc968da840df22669cd0386862b9e8ca9215feff8cc8efe` | `assets/data/l10n/vi/world_scripted_events.json` |
| `471017144111f2227617d603747caa07f3bcbd0bb9cf7f22f971ce9953f026c1` | `assets/data/l10n/en/world_scripted_events.json` |
| `c56c6eb2196917568b9d7a05501bedf5030c2920e1001e0695d2c682a1a89ce1` | `assets/data/npc_dialogue_lines.json` |
| `7ed97b2c4a0634c23d51b1360b79749ac490e3e2d8162628cfb2260d75b08f95` | `assets/data/l10n/vi/npc_dialogue_lines.json` |
| `0215795aa5145457fb3e0422e4eacbb2392984686854c544cff31c31ea5683cc` | `assets/data/l10n/en/npc_dialogue_lines.json` |
| `92015bfb7507549190541204f974e977461c096bd430e34dfa5e68099f2149e4` | `assets/data/cast_life_events.json` |
| `e78250fb9df29e040f79ac4d4efcc66aba6616f4279f86a822bcc6843936b9b4` | `assets/data/l10n/vi/cast_life_events.json` |
| `9916d1dad0ad21bad61826d78878e9774b4a89f338bf25d68357ee05c588c362` | `assets/data/l10n/en/cast_life_events.json` |

---

## 6. Exact Selective Commit Scope (Do NOT Touch Parallel-Thread Files)

**Include ONLY:**
- `design/world/depth/act8_deepening/` (schema, lore brief, crosslink contract, rubrics, 3 outlines, 3 staging packs)
- `tools/design/world/check_act8_packs.py`
- `tools/design/world/merge_act8.py`
- `tests/unit/events/act8_deepening_test.gd`
- `tests/unit/events/act8_deepening_test.gd.uid`
- `production/qa/act8-deepening-2026-12-06.md`
- The 21 live data & L10n files listed in Section 5 above (note: in a shared checkout containing uncommitted Act VII deltas in those same 21 JSON files, commit selectively with Act VII or per coordinator instruction).

**Strictly EXCLUDE (untouched by Act VIII):**
- `src/ui/greybox/map_screen.gd`, `assets/data/combat_effects.json`, `assets/data/world_history.json`, `assets/data/items_named.json`, `assets/data/items_cong_phap.json`, `assets/data/cast_ratings.json`, `assets/audio/`, `assets/data/l10n/zh_CN/`, `design/world/depth/act7_2026_12_06/`, `assets/data/world_names.json`, `assets/data/world_place_lore.json`, `assets/data/l10n/{vi,en}/world_place_lore.json`.
