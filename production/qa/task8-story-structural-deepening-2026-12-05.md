# Task 8 — Story Structural Deepening (*Nhánh Đặc Biệt · Đạo Lữ Thành Đôi · Sử Thi Phân Nhánh*) Final Integration, Verification & Release Report (2026-12-05)

## Executive Summary

**Verdict:** **PASS — All Verification Gates Green & Fresh Windows Release Export Verified (Uncommitted).**

Task 8 (`T8-FINAL`) merged all four validated Task 8 content packs into live game data and bilingual VI/EN L10n overlays via the deterministic idempotent merger [`tools/design/world/merge_task8_2026_12_05.py`](../../tools/design/world/merge_task8_2026_12_05.py) (**`0` byte diffs on Run 2** across all 6 target files), wired **`visible_when_locked: true`** across all **`90`** Task 8 conditional Special-Branch choices (with explicit canonical bilingual `lock_hint_vi`/`lock_hint_en` on all `20/20` world-flag and cast-alive gates), proved **`0` dead ends / `0` soft-locks** via exhaustive Python DFS across all **`28`** expanded/new stories (`119/119` reachable stages, `789` choice×outcome transitions), and verified every engine, test, balance, L10n, UI-crawl, compendium, and Windows release export gate strictly serially.

---

## 0. Hardening Pass (2026-12-05, post-integration)

A content-lane fix pass followed the first integration. Counts above describe the first run; the live totals after hardening are **`106`** Special-Branch choices with `visible_when_locked: true` (the original `90` plus the T8-2 vow/war-alternative choices, ten promoted callbacks, and the new gates) and **`36`** explicit bilingual lock hints (every opaque `has_flag` / `person_alive` / `var_cmp` / non-war `not` predicate). The merger now derives these counts instead of asserting constants.

- **Packs edited:** `pack_task8_branching_epics_{a,b}`, `pack_task8_post_daolu_chapters`, `pack_task8_secret_choices`; new `pack_task8_hardening.json` (`callbacks`: 12 hidden reactive callbacks on `st_ens_*_{3a,3b}` reading the 24 mid-chapter flags plus 2 path-specific callbacks on `st_a5_08_c`; `promotions`: 10 callbacks promoted to visible special branches).
- **Merger:** `_dfs_verify_story` reads `init` / `min` / `max` and handles `clear_flag`; opaque-predicate hint detection follows the contract; expected-count constants removed.
- **Content:** `wfl_121..136` rewritten (no "đạo lữ {you}", unified EN POV, `exclude_cast_keys` for self-gossip); `story_dl_01_to_cam_loan`..`16` finales no longer let `dao_glimpse` lose to the failure branch, harmony now matters, rewards vary by archetype; Đới Tàm Nương anachronism fixed in `story_dl_16`; future-flag gates replaced with `any(flag, build/rank)`; ensemble ties use `tie_kind` + `cast_key`; `sect_at_war` branches have rogue-compatible alternatives; T8-1 tree-point injections carry a stat check (difficulty 40) and a soft failure; labels follow `Action (Stat)` with no `[Tag]` prefix.

---

## 1. Engine & UI — Visible Special Branches (`visible_when_locked: true`)

| Layer | File(s) | Capabilities Delivered |
|---|---|---|
| **Schema & Validator** | `src/gameplay/events/event_data_validator.gd`, `src/gameplay/events/event_validator.gd` | Validates `visible_when_locked: bool` and `lock_hint_vi`/`lock_hint_en` (`1..200` chars); auto-derives crisp VI/EN trigger descriptions for `player_has_way`, `tie_kind`, `sect_at_war`, `sect_id`, `sect_rank_min`, `realm_min`, `attitude_min`, `has_trait`, `all`, `any`; prioritizes explicit `lock_hint_vi`/`lock_hint_en` overrides so `CentreWindow` never shows a generic placeholder. |
| **Template & Resolver** | `src/gameplay/events/event_template_source.gd`, `src/gameplay/events/event_resolver.gd`, `src/gameplay/events/event_engine.gd`, `src/gameplay/session/advisor.gd` | Preserves locked `visible_when_locked` choices for player events (`not npc_mode`), blocks resolution of locked choices, propagates `lock_reason_vi/en` & `unlock_reason_vi/en` cleanly through `Advisor` and `EventResolver`. |
| **Event UI** | `src/ui/windows/centre_window.gd` + `assets/l10n/ui/{vi,en}.po` | Renders `✦ Special Branch` / `✦ Nhánh Đặc Biệt` visual badge, unlocked-reason subtitle/tooltip when satisfied, and locked disabled state with explicit localized requirement hint when unmet. |
| **Automated Unit Coverage** | `tests/unit/events/special_branch_choices_test.gd` | `+1` unit / `+6` test cases covering `visible_when_locked` preservation, locked-choice refusal, bilingual requirement hints, and `CentreWindow` rendering. |

### Live Special-Branch Inventory (`90` Choices with `visible_when_locked: true`)

- **T8-1 Secret / Build-Reactive 4th Choices:** **`50`** conditional `c3` choices injected onto `50` existing Acts I–VI story events (`4` choices each, `100%` VI & EN choice parity), including **`6/6` cross-lane hub alignments** (`st_ens_al_2`, `st_ens_pb_2`, `st_ens_tp_2`, `st_ens_if_2`, `st_ens_ea_2`, `st_ens_cp_2`) where `c3.always` carries the exact `story_stage` transition matching its branch flag (`<= 3` effects per bucket).
- **T8-2 Post-`dao_lu` Stage-2 Special Branches:** **`16`** conditional choices across the `16` new `story_dl_01..16` companion chapters.
- **T8-3 Act III Branching Mid-Stage Special Branches:** **`12`** conditional choices across the `12` new `st_ens_*_{2a,2b}` mid-story events.
- **T8-4 Act V Branching Mid-Stage Special Branches:** **`12`** conditional choices across the `12` new `st_a5_*_{b1,b2}` mid-story events.
- **Top-Level Condition Breakdown (`90` total):** `player_has_way` (`36`), `has_flag` (`12`), `any` compound (`12`), `sect_at_war` (`10`), `realm_min` (`7`), `tie_kind` (`6`), `sect_rank_min` (`4`), `sect_id` (`3`).
- **Explicit Bilingual `lock_hint_{vi,en}` Overrides (`20/20`):** Attached to all `20` choices referencing `has_flag` or `person_alive` (`12` T8-1 world-event gates, `6` T8-3 compound era/cast gates, `2` T8-4 saga-completion gates), all `<= 120` chars, `0` `"Kim Đan"`, `0` bare Hán-Việt in EN, naming the exact canonical world event, saga, or cast member.

---

## 2. Post-`dao_lu` Companion Life & Tribulation Chapters (`T8-2`)

Added **`16`** 3-stage post-`dao_lu` companion chapters (`story_dl_01..16`, `48` events, `64` VI/EN L10n records) and **`16`** bilingual couple-fame `world_flag_lines` (`wfl_121..136`, lifting `npc_dialogue_lines.json` `world_flag_lines` from `120 -> 136` in base + VI + EN):

| # | Story ID | Cast Key | VI Title | EN Title |
|---:|---|---|---|---|
| 1 | `story_dl_01_to_cam_loan` | `to_cam_loan` | Loan Phượng Hòa Minh | Phoenix & Luan in Concert |
| 2 | `story_dl_02_ve_tinh_han` | `ve_tinh_han` | Tinh Hà Tịnh Kiếm | Starlight Swords, Shared Watch |
| 3 | `story_dl_03_tan_tuyet_cam` | `tan_tuyet_cam` | Tuyết Cầm Ấm Rượu | Warm Wine Beneath Snow Strings |
| 4 | `story_dl_04_hua_thanh_dao` | `hua_thanh_dao` | Đào Hoa Tùng Ấm | Peach Blossoms by Ancient Pine |
| 5 | `story_dl_05_tieu_lac_anh` | `tieu_lac_anh` | Tà Dương Tịnh Kiên | Shoulder to Shoulder at Dusk |
| 6 | `story_dl_06_tham_tich_vu` | `tham_tich_vu` | Tịnh Tán Thính Vũ | One Umbrella in Night Rain |
| 7 | `story_dl_07_bach_ngung_lo` | `bach_ngung_lo` | Ngưng Lộ Giữ Ấm | Frost Holding Quiet Warmth |
| 8 | `story_dl_08_tham_chieu_anh` | `tham_chieu_anh` | Nhật Nguyệt Đồng Quang | Daylight and Eclipse as One |
| 9 | `story_dl_09_do_thanh_tieu` | `do_thanh_tieu` | Thanh Tiêu Điều Hỏa | Jade Flute, Shared Furnace |
| 10 | `story_dl_10_trieu_xich_ha` | `trieu_xich_ha` | Xích Hà Đệ Thất Kiếm | Seventh Dusk-Blade Together |
| 11 | `story_dl_11_vuong_kim_tri` | `vuong_kim_tri` | Kim Tri Đồng Tâm Ấn | Golden Seal, Unbought Heart |
| 12 | `story_dl_12_ninh_da_dang` | `ninh_da_dang` | Dạ Đăng Bến Ấm | Unlaced Boots by One Hearth |
| 13 | `story_dl_13_to_ngan_tuyet` | `to_ngan_tuyet` | Ngân Tuyết Song Trâm | Silver Hairpins on Frost Veins |
| 14 | `story_dl_14_chu_hoa_linh` | `chu_hoa_linh` | Minh Vũ Hộ Hỏa | Gentle Plume, Sheltering Flame |
| 15 | `story_dl_15_diep_hoang_ha` | `diep_hoang_ha` | Vãn Hà Song Tửu Kiếm | Evening Glow, Two Cups & Blades |
| 16 | `story_dl_16_nguyet_thanh_tra` | `nguyet_thanh_tra` | Nguyệt Trà Bốn Mùa | Four Seasons, One Moon Kettle |

---

## 3. Flagship 5–6 Stage Branching Epics (`T8-3` & `T8-4`) & DFS Zero-Softlock Proof

Expanded **`12`** flagship sagas (`6` Act III Ensemble Sagas to `6` stages each + `6` Act V World-Era Sagas to `5–6` stages each), applying all `28` `T8-3` + `3` `T8-4` (including `retarget_story_stage`) routing patches and upserting **`+24`** mid-story branching events (`12` `st_ens_*_{2a,2b}` + `12` `st_a5_*_{b1,b2}`) with full VI/EN L10n parity:

| Track | Story ID | Stages | VI Title | EN Title |
|---|---|---:|---|---|
| Act III | `story_ens_prodigy_backstage` | 6 | Thập Phương Tân Tú: Sau Bức Màn | Ten-Directions Prodigy: Backstage |
| Act III | `story_ens_ice_fire_vein` | 6 | Băng Hỏa Giao Mạch: Ước Bắc Nam | Ice and Flame: North-South Pact |
| Act III | `story_ens_eclipse_altar` | 6 | Nhật Thực Chi Dạ: Thiên Xu Đàn | Eclipse Night: Star-Pivot Altar |
| Act III | `story_ens_thirteen_pavilions` | 6 | Thập Tam Các: Liên Minh Trung Môn | League of Thirteen Pavilions |
| Act III | `story_ens_autumn_lantern_banquet` | 6 | Hồng Nhan Tứ Tuyệt: Đêm Thu | Autumn Banquet: Four Heroines |
| Act III | `story_ens_century_promise` | 6 | Thế Hệ Kế Thừa: Hẹn Trăm Năm | Inheritors: A Century Promise |
| Act V | `story_a5_01_celestial_observatory` | 6 | Thiên Thê Quan Tinh: Đài Trăm Năm | Celestial Ladder: Century Wonder |
| Act V | `story_a5_02_western_drought_rain` | 6 | Tây Cương Cầu Vũ: Đại Hạn Cát Cháy | Prayers for Rain: Western Drought |
| Act V | `story_a5_03_dynastic_wedding_intrigue` | 6 | Hoa Chúc Ngầm Đao: Tiệc Liên Minh | Blades Under Wedding Lanterns |
| Act V | `story_a5_04_phantom_night_market` | 6 | Hắc Thị Quỷ Phiên: Mười Đêm Sương | Ten Nights of the Phantom Market |
| Act V | `story_a5_06_star_iron_crater` | 6 | Tinh Vẫn Lạc Hải: Hố Sao Thiên Thiết | Where Stars Fell: Star-Iron Crater |
| Act V | `story_a5_08_century_lanterns_epilogue` | 5 | Hoa Đăng Bách Niên: Hồi Ức Cửu Châu | Century Lanterns: Nine Provinces |

**Exhaustive Python DFS Proof (`merge_task8_2026_12_05.py`):**
- **Scope:** All `12` expanded sagas (`36 + 35 = 71` stages) + all `16` post-`dao_lu` chapters (`48` stages) = **`28` stories / `119` stages**.
- **Coverage:** Every choice (`c0..c3`) and every `success`/`failure` outcome modeled under exact `EventEngine` stage-condition and flag/variable semantics.
- **Result:** `stages_visited = 119/119` (`100%`), `transitions = 789`, `done_paths = 289`, `fail_paths = 24`, **`dead_ends = 0`**, **`soft_locks = 0`**, **`self_loops = 0`**.

---

## 4. Cumulative Acts I–VI + Tasks 7–8 Living-World Totals

| Content Domain | Pre-Task 8 | Post-Task 8 | Delta |
|---|---:|---:|---:|
| Authored Stories (`events_stories.json`) | 160 | **176** | +16 (`story_dl_01..16`) |
| Story Events (`events_stories.json`) | 371 | **443** | +72 (+24 branching + 48 post-`dao_lu`) |
| `events_stories` L10n Records (VI / EN) | 531 / 531 | **619 / 619** | +88 / +88 |
| Visible Special-Branch Choices (`visible_when_locked: true`) | 0 | **90** | +90 (`20` explicit `lock_hint_{vi,en}`) |
| Playable Event Hooks (`events_hooks.json`) | 573 | **573** | — |
| Quest Templates (`quest_templates.json`) | 66 | **66** | — |
| Scripted World Events / Branches (`world_scripted_events.json`) | 168 / 504 | **168 / 504** | — |
| `CastLifeEngine` Scenarios (`cast_life_events.json`) | 60 | **60** | — |
| Autonomous 3-Stage Courtships / Stages | 12 / 36 | **12 / 36** | — |
| Timed Cast Arrivals (`cast_life_events.json`) | 16 | **16** | — |
| Bespoke Cast `person_lines` (`npc_dialogue_lines.json`) | 90 | **90** | — |
| Relationship `bond_lines` (`npc_dialogue_lines.json`) | 66 | **66** | — |
| Reactive `world_flag_lines` (`npc_dialogue_lines.json`) | 120 | **136** | +16 (`wfl_121..136`) |
| `regional_rumours` (`20/20` regions × 4) | 80 | **80** | — |
| Installed Cast Portraits | 2,102 | **2,102** | — |

---

## 5. Full Serial Verification Matrix (Zero Overlapping Godot Processes)

| Gate | Command / Scope | Result | Key Metrics |
|---|---|---|---|
| **Merger & Idempotency** | `python -I tools/design/world/merge_task8_2026_12_05.py` (×2) | **PASS** | `0` errors, **`0` byte diffs** on Run 2 across all 6 files; DFS `119/119` stages, `789` transitions, `0` dead ends |
| **EventDataValidator & Story Counts** | `cast_dao_awakening_stories_test.gd` | **PASS** | `4/4` cases (`7.7 s`), `0` errors / `0` warnings, `176` stories / `443` events verified |
| **L10n Launch CI + Glossary C1–C10 + Godot `font_check`** | `python -I tools/l10n/run_l10n_ci.py` | **PASS** | `C_ui = 1.0000/1.0000` (`3,802` keys), `C_data_P0 = 1.0000/1.0000` (`11,684` recs), `C_data_P1 = 1.0000/1.0000` (`7,061` recs), `K_collision = 0`, `world_history_bare_hv = 0/1,009`, `G_tofu = 0`, `bbox_clips = 0`, `violations = 0` |
| **Compendium Verification** | `python -I tools/site/verify_site.py` | **PASS** | **`29/29 PASS`** (`4,476` files, `752.90 MB`, WASM & Node VM checks green) |
| **Full GdUnit4 Suite** | `python -I tools/run-tests-balanced.py --all --jobs 10` + `--isolate` re-check | **PASS** | **`356/356` units / `2,799/2,799` cases (`84/84` buckets, `0` errors, `0` failures, `0` orphans)** — `79/84` buckets green immediately (`426.1 s`, `9.40x`); all `5` 10-way CPU-contention timing edges (`ui_l10n_ime_refresh_test.gd` `53.33 ms`, `step13b_and_world_ticker_test.gd` `20.44 ms`, `dao_way_loader_test.gd` `51.82 ms`, `refining_success_fuel_knapsack_test.gd` `1.079 ms`, `live_locale_switch_and_w8_test.gd` `50.43/51.91 ms`) verified **`27/27` PASS** in `--isolate` (`106.9 s`) |
| **150-Year Acts I–VI Deep-Weave Probe** | `probe_act6_deep_weave_150y.gd` (seed `101`, `1200 -> 1350`) | **PASS** | **`PROBE VERDICT: PASS`** (`86.3 s`) — `168/168` scripted events, `16/16` arrivals, `57/60` scenarios (`87` fires), `12/12` courtships to `dao_lu`, `90/66/80/136` VI+EN voice sweeps (`0` errors, `0` leftover tokens, `99` live active `world_flag_lines`, `20/20` dynamic rumors), `7/7` great sects active, `s1` Y1260 `thriving` (`121,708.8`, `0` wars), `d_scale_in_band = true`, `|gap|_max = 5.143e-7` (`rel = 1.575e-13`) |
| **60-Year Macro Balance (Seed 101)** | `world_sim.gd --seed 101 --years 60 --ratings off --out none --json` | **PASS** | `123.41 ms/season`, `7/7` great sects `thriving` (`0` collapses), `s1` `thriving` (`124,954.8`, `0` wars), `d_scale_in_band = true`, `|gap|_max = 4.598e-7`, `ac_re_37 = 0`, `hoard = 0` |
| **60-Year Macro Balance (Seed 202)** | `world_sim.gd --seed 202 --years 60 --ratings off --out none --json` | **PASS** | `128.55 ms/season`, `7/7` great sects `thriving` (`0` collapses), `s1` `thriving` (`113,899.2`, `0` wars), `d_scale_in_band = true`, `|gap|_max = 4.298e-7`, `ac_re_37 = 0`, `hoard = 0` |
| **Headless UI Crawler** | `crawl_ui.gd` → `production/qa/evidence/task8-deepening-2026-12-05/ui-crawl-task8-2026-12-05.json` | **PASS** | `632` screens visited, `runtime_findings = 0`, `raw_l10n_key = 0`, `orphan_delta = 0` (`text_findings = 36` expected `placeholder_art` only) |
| **Godot Import Refresh** | `--headless --path . --import` | **PASS** | `exit 0` (`18.23 s`) |
| **Windows Release Export** | `--headless --path . --export-release "Windows Desktop" build/windows/TenThousandDaos.exe` | **PASS** | `exit 0` (`49.53 s`) |
| **Dual Serial Boot Smoke** | `TenThousandDaos.exe` then `TenThousandDaos.console.exe` (`--headless --quit-after 5`) | **PASS** | `.exe`: `exit 0` (`13.09 s`); `.console.exe`: `exit 0` (`14.12 s`); zero script/PCK/GDExtension errors |

### Exported Windows Release Artifacts (`build/windows/`, 2026-12-05)

| Artifact | Exact Size (Bytes) | Timestamp (Local) |
|---|---:|---|
| `TenThousandDaos.exe` | `109,212,160` | `2026-12-05 19:04:26` |
| `TenThousandDaos.console.exe` | `188,928` | `2026-12-05 19:04:26` |
| `TenThousandDaos.pck` | `2,201,938,050` | `2026-12-05 19:05:01` |
| `fight_core.windows.template_release.x86_64.dll` | `2,016,256` | `2026-12-05 19:05:02` |
| `world_core.windows.template_release.x86_64.dll` | `834,560` | `2026-12-05 19:05:02` |

### Merged File SHA-256 Fingerprints (Idempotent Run 1 == Run 2)

- `assets/data/events_stories.json`: `6f9601457f9bb8b9e8be74909b605865b7f59ec42f60c8f087732d14747a7fbd`
- `assets/data/l10n/vi/events_stories.json`: `52bffe4cce2bd5be6388bdda2b600d188f138322fe09ed380ec769752dc69c68`
- `assets/data/l10n/en/events_stories.json`: `33defab00fc10e164d6366f1f3af541e5145f938633fa92df066c37792bf74d1`
- `assets/data/npc_dialogue_lines.json`: `325d4d1357595435061083d8fc844e6483e46aa3d9bec458d8299b48b8e6ac5b`
- `assets/data/l10n/vi/npc_dialogue_lines.json`: `0db308f4c15e291a5fad83c9d9127253e21a84032610d70dee9d51a17292bea6`
- `assets/data/l10n/en/npc_dialogue_lines.json`: `bfe7f6870f4f8d2f0c8ac2e9e8dfb393c3a488e91762c05254e2735550db04e9`

---

## 6. Post-Ship Hardening Rounds 1–3 & Visual QA Summary (2026-12-05)

**Final Hardened Verdict:** **PASS — Engine Hardening, Sharded 6-Lane Content Polish, 1280×720 Visual QA, Full Suite (`2,829/2,829`, `0` Retries), GDD Sync & Fresh Windows Release Export 100% Verified (Uncommitted, Ready for Selective Commit).**

### 6.1 Engine & UI Hardening (Rounds 1–3)

- **Fail-Closed Stamping & Resolved-NPC Evaluation:**
  - `EventTemplateSource.fill_template()` stamps private `_lock_stamped: true` (plus `locked: not cond_met` on `visible_when_locked: true` choices) using the NPC-bound environment; `EventValidator.normalize()` trusts `_lock_stamped` strictly when `not source.begins_with("llm")` and strips `_lock_stamped` on output. Without an authoritative stamp and without `env`, normalization fails closed (locking `visible_when_locked` choices and dropping unstamped non-`vwl` conditional choices). `EventDataValidator.validate_event_record()` rejects authored `locked` / `_lock_stamped` as runtime-only keys.
  - `EventTemplateSource.env_for_filled()` and `EventEngine._env_with_bound_npc()` rebind `env.other` to `raw_ev.npc.id_resolved` across pulse (`_draw_pulse_now`), hook (`_fire_hook_now`), and `Narrator.generate_event()` paths.
  - `EventConditions.evaluate()`: `person_alive` resolves `cast_key` first (returning `{}` when `db == null` instead of falling back to `env.other`); `tie_kind` accepts optional `cast_key`.
- **Recursive Condition Describer & Data Contract #4:**
  - `EventValidator._describe_cond_parts()` / `_cp()` generates both `lock_reason_{vi,en}` (`"Cần: ..."` / `"Requires: ..."`, prefixing every clause leaf in compound locked hints with `✓`/`✗` when `mark = true` and `env` is present) and bare `unlock_reason_{vi,en}` (`"Mở khóa nhờ: ..."` / `"Unlocked by: ..."`), indexing both `world_history.people` and `cast_life_events.timed_arrivals` in `_person_name_by_cast_key`, with canonical EN/VI Dao Way (`_way_names`) and category (`_way_category_names`: `arts` → `Nghệ Đạo`, `craft` → `Công Nghệ`, `element` → `Nguyên Tố`) names.
  - `EventDataValidator` Contract #4 enforces non-empty dict `show_conditions` on `visible_when_locked: true`, paired `lock_hint_{vi,en}` `<= 120` chars (`MAX_LOCK_HINT_CHARS = 120`), mandatory explicit hints on opaque predicates (`_has_opaque_predicate`: `has_flag`, `person_alive`, `var_cmp`, non-`sect_at_war` `not`), and warns when `visible_when_locked` appears on an `npc_capable` event.
- **Dialogue Self-Gossip Exclusion:** Added optional `exclude_cast_keys: Array[String]` on `world_flag_lines`, filtered in `DialogueVoice._entry_excludes_speaker()` / `pick_world_reaction()` (warn-once + fail-closed on malformed types) and CI-validated by `DialogueVoice.validate_exclude_cast_keys()` inside `InteractionValidator._validate_lines()` (also checking known cast keys), preventing spouses and named third-party NPCs from third-person self-gossip on `wfl_121..136`.
- **Locked-Choice Short-Circuits & Modal Layout:**
  - Short-circuited locked choices across `Advisor.event_choice_preview` (`mode: "locked"`, skipping talismans/odds/trial fights), `Advisor.actions` (omitting locked choices), `GameSession.toggle_utility_talisman` / `preview_event_choice` (`code: "locked"`), and Capability #20 hostile evasion (`EventEngine._draw_pulse_now` & `GameSession`).
  - `CentreWindow` hides `AlwaysCost`, `OutcomeSummary`, and odds badges on locked cards, bounds the choice stack inside `ButtonsScroll` (`BUTTONS_MAX_VIEWPORT_FRACTION = 0.45`), and adds coalesced deferred `queue_fit_height()`, `refresh_focus_trap()`, and `clear_external_bars()`.
- **Unit Coverage (`tests/unit/events/special_branch_choices_test.gd`):** Expanded across Rounds 1–3 to **`36/36` passing test cases** (`32/32` through Round 2 + `4` Round-3 regression cases covering `Narrator.generate_event` NPC-bound compound hints, `InteractionValidator` `exclude_cast_keys` type + known-key validation, `timed_arrivals` pre-spawn name lookup, `person_alive` `cast_key` with `db == null`, and `_cp_has_way` category `min_count` wording).
- **3 Real UI Bugs Caught & Fixed During 1280×720 Visual Inspection:**
  1. **`AlertRow` Z7 Modal Stacking Overlap (`src/ui/greybox/map_screen.gd`, `_position_alert_row`):** Dropped `_alert_row.z_index = 0` whenever `_dim.visible` or `_full.visible` is active so HUD alert pills never float over blocking Z7 Event Cards.
  2. **Localized EN Stat Badges (`src/ui/windows/centre_window.gd`, `_stat_label`):** Localized stat check pill labels cleanly across VI & EN (e.g., `ngo_tinh` → `Comprehension`, `than_thuc` → `Divine Sense`, `dao_tam` → `Dao Heart`, `mi_luc` → `Presence`) instead of leaking Vietnamese stat names on EN cards.
  3. **`AlwaysCost` Internal Plumbing Filter (`src/ui/windows/centre_window.gd`, `_format_always_costs`; `src/gameplay/session/game_query.gd`, `_summarize_choice_outcomes`):** Filtered internal narrative plumbing effects (`story_stage`, `story_end`, `set_flag`, `clear_flag`, `var_add`, `var_set`, etc.) out of player-facing `AlwaysCost` and `OutcomeSummary` lines while localizing visible resource/stat costs.

### 6.2 Content Hardening (Rounds 1–3 — Sharded 6-Lane Editorial Polish)

- **Sharded Editorial Polish:** Completed 6-lane hardening across all **`16`** post-`dao_lu` chapters (`story_dl_01..16`, active-only `harmony` variable), all **`16`** couple-fame reactive lines (`wfl_121..136`, `exclude_cast_keys` covering spouses + named third parties), all **`50`** T8-1 conditional 4th choices, all **`12`** expanded 5–6 stage epics (`bond >= 2` gates across expanded epics), and `10` Act V crossovers.
- **Hardening Pack (`design/world/depth/task8_2026_12_05/pack_task8_hardening.json`):** **`26` reactive callbacks**, **`34` `visible_when_locked` promotions**, **`22` `failure_bond_removals`**, **`1` `choice_effect_patches`**, and **`11` `base_event_text_patches`**.
- **Final Live Shipped Totals:** **`176` stories / `443` story events**, **`140` live `visible_when_locked` choices** (**`73` explicit bilingual hints** + **`67` auto-derived hints**), **`136` `world_flag_lines`**, **`0` byte diffs on Run 2** of `merge_task8_2026_12_05.py`.
- **Choice-Condition-Aware DFS Proof (`28` stories):** **`119/119` stages visited**, **`2,210` transitions**, **`1,205` done paths**, **`0` dead ends / `0` soft-locks / `0` self-loops**.

### 6.3 Final Hardened Verification Matrix

| Gate | Scope / Artifact | Result | Key Metrics |
|---|---|---|---|
| **Merger & Choice-Condition-Aware DFS** | `python -I tools/design/world/merge_task8_2026_12_05.py` (×2) | **PASS** | `176` stories / `443` events / `136` `world_flag_lines` / `140` live `visible_when_locked` (`73` explicit + `67` auto; `26` callbacks, `34` promotions); `0` byte diffs on Run 2; DFS `119` stages / `2,210` transitions / `1,205` done paths / `0` dead ends |
| **L10n Launch CI + Glossary + Font Check** | `python -I tools/l10n/run_l10n_ci.py` | **PASS** | **`0` violations** across UI & data overlays + Godot `font_check` |
| **Compendium Verification** | `python -I tools/site/verify_site.py` | **PASS** | **`29/29 PASS`** |
| **Full GdUnit4 Suite** | `python -I tools/run-tests-balanced.py --all --jobs 8` | **PASS** | **`2,829/2,829` cases (`356` units, `69` buckets, `0` failures, `0` retries)**, incl. `special_branch_choices_test.gd` (`36/36` live cases) |
| **150-Year Acts I–VI Deep-Weave Probe** | `probe_act6_deep_weave_150y.gd` | **PASS** | `PROBE VERDICT: PASS` |
| **60-Year 2-Seed Macro Balance** | `world_sim.gd` (seeds `101` & `202`, `60` years) | **PASS** | Both seeds `101` & `202` **PASS** (`d_scale_in_band = true`, `0` great-sect collapses) |
| **Headless UI Crawler** | [ui-crawl-task8-hardening-2026-12-05.json](../../production/qa/evidence/task8-hardening-2026-12-05/ui-crawl-task8-hardening-2026-12-05.json) | **PASS** | **`632` screens visited**, **`0` runtime findings**, **`0` orphan delta** |
| **1280×720 Visual QA Screenshots** | `production/qa/evidence/task8-hardening-2026-12-05/` | **PASS** | 4 retained captures inspected & verified: `centre_special_locked_vi.png`, `centre_special_locked_en.png`, `centre_special_unlocked_vi.png`, `centre_special_unlocked_en.png` |
| **Fresh Windows Release Export & Dual Boot Smoke** | `build/windows/` (`TenThousandDaos.exe`, `TenThousandDaos.console.exe`, `TenThousandDaos.pck`) | **PASS** | Fresh export (`TenThousandDaos.exe` `109,212,160 B`, `TenThousandDaos.console.exe` `188,928 B`, `TenThousandDaos.pck` `2,306,030,790 B`, `2026-12-06 00:47`); both `.exe` & `.console.exe` boot-smoke **`exit 0`** |

### 6.4 Final Hardened Merged File SHA-256 Fingerprints (Run 1 == Run 2)

- `assets/data/events_stories.json`: `57d3369dcd890cac3122f1f34ec24177e5e3f5adcf33bed0959535abb1ac5336`
- `assets/data/l10n/vi/events_stories.json`: `5f5a3275fa9d089df3db16142614223c906614c36606dc261770227ace79912e`
- `assets/data/l10n/en/events_stories.json`: `f1528a5a67a81b9bc0d37f8354a9ff28a9fa51cc154253e6a565a524b03fe58c`
- `assets/data/npc_dialogue_lines.json`: `483823bf4aef27969a6a86fe7af3cb0d6d9cc377c97d6c9eee38e9ca903838fc`
- `assets/data/l10n/vi/npc_dialogue_lines.json`: `0001e2b3429feb6237a984932c0222262bcde7ed53491faf3cbfd6661674db60`
- `assets/data/l10n/en/npc_dialogue_lines.json`: `8a808d94b53fb84b0a2682bfc98474a8a788200339267a248201209ed0530586`
