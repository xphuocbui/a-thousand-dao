# Act VI ("The Deep Weave") & Task 7 Master Story Polish Pass — Final Integration & Verification Report (`2026-12-05`)

> **Verdict:** **PASS (ALL GATES GREEN — STRICTLY SERIAL EXECUTION, ZERO UNRESOLVED FAILURES)**  
> **Scope:** Final serial integration of **Act VI (*Thiên Địa Đại Chức* — The Deep Weave)** and **Task 7 (`gemini-4-neon`, `high`) Master Story Polish Pass** covering all **`68` session-authored storylines (`243` events · `311` EN L10n records)**, full regression/L10n/compendium/sim/UI-crawl verification, and fresh Windows Desktop release export + dual headless boot smoke.  
> **Guardrails Honored:** Zero git commits created; `design/audio/`, `prototypes/audio/`, and `design/gdd/` untouched; zero overlapping Godot processes across all verification & export steps.

---

## 1. Executive Summary

### 1.1 Act VI (*Thiên Địa Đại Chức* — The Deep Weave)
Act VI wove the entire Acts I–V living-world tapestry together across all 5 content staging packs (`tools/design/world/merge_act6_2026_12_05.py`):
- **Deep-Weave Cast-Life Scenarios & Next-Gen Courtships (`cast_life_events.json`):** `+24` cross-generational, sequel-chain, and Act V-reactive autonomous scenarios (`cl_dw_01..24`, `36 → 60` total) and `+4` next-generation 3-stage courtship arcs (`court_09..12`, `8 → 12` arcs / `24 → 36` stages) with full VI & EN overlays.
- **Arrival Stories & World-Era Sagas (`events_stories.json`):** `+8` timed-arrival heroine stories (`story_arr_01..08`) and `+8` world-era sagas (`story_a5_01..08`) totaling `+16` stories (`144 → 160`) and `+60` story events (`311 → 371`), plus `+76` VI & `+76` EN L10n records (`531/531`).
- **Deep-Weave Hooks & Era-Connected Quests:** `+12` deep-weave hooks (`ev_a6_cl_01..12`, `events_hooks.json` `561 → 573`) and `+12` era-connected quest templates (`qt_a6_01..12`, `quest_templates.json` `54 → 66`).
- **Full-Cast Voices, Bonds & Dynamic Rumors (`npc_dialogue_lines.json`):** `+42` bilingual `person_lines` (`48 → 90`), `+42` `bond_lines` (`bl_25..66`, `24 → 66`), and `+40` `regional_rumours` (`rr_a6_r01_01..rr_a6_r20_02`, `40 → 80`, reaching `4` per region across all `20/20` regions including `20/20` live-unlockable dynamic era rumors).

### 1.2 Task 7 (`gemini-4-neon`, `high`) Master Story Polish Pass
All **`68` storylines (`243` events · `311` EN L10n records)** authored across Acts I, II, III, and VI were critically audited and rewritten across 5 parallel Neon-High batches (`design/world/depth/task7_polish_2026_12_05/polish_batch_01..05.json`: `14 + 14 + 14 + 13 + 13 = 68` stories; `50 + 47 + 48 + 50 + 48 = 243` events) and merged deterministically in-place via `tools/design/world/merge_task7_story_polish_2026_12_05.py`:
- **Idempotency & Integrity:** `160` total stories / `371` total events / `531` VI / `531` EN records unchanged in count and exact order; **`100%` original flag preservation verified (`331` `set_flag`, `147` `has_flag`, `68` `fail_flags`, `0` dropped)**; Run 2 produced **`0` byte diffs** across all 3 live JSON files (`events_stories.json`, `l10n/vi/events_stories.json`, `l10n/en/events_stories.json`).
- **Literary Depth & Sensory Craft:** Transformed compressed narrator summaries into tactile, multi-voice xianxia scenes grounded in canonical `world_history.json` cast politics, physical props, Phase-1-to-Phase-2 twenty-year callbacks, and era foreshadowing across both VI and EN.
- **Mechanical Differentiation & Budget Compliance:** Replaced duplicate Stage 1/2 choice rewards with meaningful roleplay tradeoffs, added canonical `dao_glimpse` payoffs across Act I heroine finales, enriched sparse failure outcomes within the `<= 3` effects/outcome cap, and eliminated every single `> 80`-char choice-label overflow (`117 → 0`).

---

## 2. Major Canon, Bug, Budget & Terminology Fixes Caught in Task 7

### 2.1 Prose Depth & Choice-Label Budget Metrics (`243` Upgraded Events)

| Metric | Before Task 7 | After Task 7 | Delta |
|---|---:|---:|---:|
| **VI Event Body Length (avg / min–max)** | `319.2` chars (`227–421`) | **`529.2` chars (`351–709`)** | **`+210.0` chars (`+65.8%`)** |
| **EN Event Body Length (avg / min–max)** | `326.0` chars (`226–487`) | **`529.4` chars (`365–707`)** | **`+203.4` chars (`+62.4%`)** |
| **VI Choice Labels `> 80` chars (max)** | `48` overflows (max `107`) | **`0` overflows (max `80`)** | **`-48` (`100%` eliminated)** |
| **EN Choice Labels `> 80` chars (max)** | `69` overflows (max `130`) | **`0` overflows (max `80`)** | **`-69` (`100%` eliminated)** |
| **Total Choice-Label Overflows (`> 80` chars)** | `117` (`48` VI + `69` EN) | **`0`** | **`-117` (`100%` clean)** |
| **Original Story/World Flags Preserved** | `331 set` / `147 has` / `68 fail` | **`331 set` / `147 has` / `68 fail`** | **`0` dropped (`100%`)** |

### 2.2 Canon Gender, Persona & Trait Bugs Fixed (`5` Major Defects)
1. **Mistress Phan Vật Hoa (`story_arr_06_khang_kim_uyen`, `st_arr_06_c`):** Canonically female Mistress of Thiên Bảo Trai (plain grey silk, single red-gold hairpin) was erroneously described stroking a beard (`vuốt râu` / `strokes his beard`) → restored canonical persona & appearance in VI and EN (plus Elder **Khang Thiên Chùy** in `st_arr_06_b` reframed from petty coin-grubber to taciturn burn-glazed smith defending his kiln-hands).
2. **Ung Thính Thiền (`story_arr_07_le_tu_vu`, `st_arr_07_b` EN):** Canonically a blind young man with milky eyes playing a three-strings-missing qin was written as `"sheathes her blade"` → fixed gender, blindness, and qin across VI and EN.
3. **Đàm Dạ Hỏa (`story_ens_scarlet_night_tide` `st_ens_sn_1/2/3a` & `story_a5_04_phantom_night_market` `st_a5_04_d` EN):** Canonically female desert-sabre enforcer was misgendered as male (`his blade`, `his hilt`, `himself`, `his watch-blade`) across two separate arcs → fixed to feminine pronouns and canonical dune-gold silk / curved sabre.
4. **Du Diễm Ca (`story_arr_03_chu_hoa_linh`, `st_arr_03_a` EN):** Canonically male fan-duelist (`sex: M`) was misgendered as female (`her haughty air`) → fixed to masculine with chrysanthemum-painted fan.
5. **Sect Master Tô Vãn Chiếu (`story_arr_05_diep_hoang_ha`, `st_arr_05_c`):** Warm applause and smiling contradicted her canonical cool, pragmatic merchant poise (thumb counting-rings, sealed `Tử Điện`) → recast into an exacting appraiser whose rare terse nod feels earned.

### 2.3 Canonical Name Drifts, Pinyin Leaks & Typos Fixed (`3` Name Drifts + `3` Leaks/Typos)
1. `Đàm Văn Trung` → **`Đàm Vãn Chung`** (`story_seed2_chuong_vu_cam`, `st_s2_cvc_2`, VI & EN)
2. `Lộ Dã Hương` → **`Lô Dã Hương`** (`story_seed2_sam_man_dang`, `st_s2_smd_1`, VI & EN) + EN typo `sprit-herb` → **`spirit-herb`** (`st_s2_smd_3`)
3. `Lữ Niệm Hạ` → **`Lữ Niệm Hà`** (`story_seed2_diep_suong_ngai`, `st_s2_dsn_1` & `st_s2_dsn_2`, VI & EN)
4. Mandarin pinyin leak `Pingye` → **`Bình Dã`** (`story_seed_chuong_vu_cam`) and inconsistent `Hạo Nguyệt Lake` → **`Hạo Nguyệt Hồ`** (`story_seed_du_nguyet_giam`)
5. Duplicate Stage-1 event titles matching parent story titles replaced with distinct, evocative titles across all 9 affected `story_seed2_*` sequels.

### 2.4 Retired Terminology, Glossary Hygiene & Design-Rule Cleanup
- **Retired Dao Source term:** Replaced `đan điền` / `dantian` with canonical **`Đạo Nguyên` / Dao Source** (`story_seed_bach_ngung_lo`, `st_ov_bnl_2`).
- **Canonical Skill-Tree Name:** Replaced `Dao Diagram` with **`Đạo Đồ`** (`story_a5_01_celestial_observatory`, `story_a5_08_century_lanterns_epilogue`).
- **Canonical EN Stat Labels:** Standardized `(Bone Structure)` → **`(Physique)`** (`story_arr_01..03`) and `(Soul Sense)` → **`(Soul Strength)`** (`story_a5_01..04`, `story_a5_06`).
- **Glossary C1/C6/C8 & Anachronism Hygiene:** Removed uncontextualized C8 `chân truyền` collisions (`story_her_tan_tuyet_cam`, `story_seed_chuong_vu_cam`), C1 `kho luyện khí` ambiguity → `bảo khố Thiên Xu` (`story_seed2_tham_chieu_anh`), bare C6 `vài tầng`/`một tầng` (`story_her_lang_hong_tieu`, `story_her2_cross_star_rain`), and modern `ba tỉnh` → canonical `ba châu` (`story_seed2_ninh_da_dang`).
- **Choice Honesty & Cost-Free Fallbacks:** Removed `linh_thach` deduction from a `check:none` fallback (`story_her_lang_hong_tieu`) and stripped misleading stat-check tags from no-check climax choices (`story_a5_01_celestial_observatory`).
- **Canonical `dao_glimpse` Payoffs Added:** Added missing canonical Dao-way glimpses across Act I heroine finales (`vu_dance`, `tinh`, `cam`, `tao_hoa`, `kiem`, `tan_parasol`, `thu`, `thai_am`, `giam_thach`, `tieu_ngao`, `suong`).

---

## 3. Compact 68-Story Critique & Improvement Ledger (`polish_batch_01..05.json`)

### Batch 01 — Act I Ten Heroines & First Four 1200-Born Seeds (`14` Stories · `50` Events)
| # | Story ID | EN Title | Ev | Avg VI | Key Weaknesses Caught → Key Upgrades Shipped |
|---|---|---|---:|---:|---|
| 1 | `story_her_to_cam_loan` | Seventh Movement on the Ash Terrace | 4 | 493 | Summary prose & missing Phượng Minh hierarchy → tactile volcanic terrace scenes, Hoa Triêu Dương / Nhiếp Tẫn Sa / Tang Kế Ti cameos, `vu_dance` `dao_glimpse` & cast-secret clue. |
| 2 | `story_her_ve_tinh_han` | Starlight Writ of North Star Hall | 4 | 486 | Abstract solemnity & missing Thiên Xu judicial cast → luminous nocturnal armillary prose, Doãn Ngọc Hành / Từ Nhật Minh / Quản Hoài Sơn grounding, `tinh` `dao_glimpse`. |
| 3 | `story_her_tan_tuyet_cam` | Warm Strings in the Sealed Pass | 4 | 472 | 2 Glossary C8 `chân truyền` collisions & compressed winter scenes → C8-clean frost-chime prose, Sở Ngọc Hồ / Tiết Hàn Mai / Thẩm Hàn Giang grounding, `cam` `dao_glimpse`. |
| 4 | `story_her_hua_thanh_dao` | Three-Century Peach-Vein Vow | 3 | 487 | Compressed 3-century guilt arc & sparse S1 failures → fragrant dawn-dew/pine-resin prose, Đàm Tùng Lại / Vi Thanh Âm / Hồ Tùng Nguyệt echoes, `tao_hoa` `dao_glimpse`. |
| 5 | `story_her_tieu_lac_anh` | Sunset-Edge Duel | 4 | 456 | Shortest Act I bodies (261–304c) & zero S1 relationship → wind-scoured Cloud Bridge scenes, Tô Vãn Chiếu / 1179 debt tension, S1 relationship & `kiem` `dao_glimpse`. |
| 6 | `story_her_tham_tich_vu` | Behind the Rain-Screen | 3 | 509 | Summary espionage tone & absent Tower leadership → noir rain-eaves prose, Mạnh Dạ Vũ / Nhiếp Vô Thanh / Kiều Mãn Lâu grounding, rumour clue & `tan_parasol` `dao_glimpse`. |
| 7 | `story_her_lam_thuy_uyen` | The Orchid Sovereign's Test | 3 | 490 | Faceless Furnace Hall friction & short prose → orchid/mist-leopard scenes, Ngu Lam Sơn / Cù Thúy Bách / Úy Thanh Diễm grounding, hidden-site clue & `thu` `dao_glimpse`. |
| 8 | `story_her_ngu_tich_nguyet` | Silver Mirror of the Moon Pavilion | 3 | 490 | Generic dreamy adjectives & thin Hàm Nguyệt cast → lakeside shell-lamp astronomy scenes, Mục Tiềm Uyên / Lam Hàm Sương / Đàm Thiềm Đăng cameos, `thai_am` `dao_glimpse`. |
| 9 | `story_her_kim_ngoc_khe` | Golden Abacus & Stolen Heirlooms | 4 | 477 | Missing Phan Vật Hoa presence & generic Metal reward → brass-lit auction/canal scenes, Phan Vật Hoa / Khang Thiên Chùy / Phòng Tứ Giá grounding, `giam_thach` `dao_glimpse` & Bình Thủy `sect_attitude`. |
| 10 | `story_her_lang_hong_tieu` | Plum Wine Under Crimson Clouds | 3 | 503 | Costly `check:none` fallback & bare C6 `vài tầng` → cost-free fallback, C6-safe `vài cảnh giới`, Mạc Quy Khư / Tư Không Hạc Niên echoes, `tieu_ngao` `dao_glimpse`. |
| 11 | `story_seed_bach_ngung_lo` | Rime Over the Warm Fissure | 4 | 512 | 6 labels `> 80c` & retired `đan điền`/`dantian` → all labels `<= 80c`, canonical `Đạo Nguyên`, Sở Ngọc Hồ / Viên Chước / Hồ Tiểu Đàm grounding, `suong` `dao_glimpse`. |
| 12 | `story_seed_tham_chieu_anh` | Eclipse on North Star Terrace | 4 | 481 | 5 labels `> 80c` (92c VI) & bare S1 rewards → all labels `<= 80c`, bronze sundial / amber iris prose, Doãn Ngọc Hành / Khương Trực Kiếm / Vệ Tinh Hàn cameos, S1 relationship & clue. |
| 13 | `story_seed_do_thanh_tieu` | Pine-Flute Antidote in the Grove | 3 | 500 | 8 labels `> 80c` (107c VI / 101c EN) & bare S1 → all 9 labels `< 80c`, resin-scented flute scenes, Đàm Tùng Lại / Hồ Tùng Nguyệt Cold Ford context, S1 relationship. |
| 14 | `story_seed_trieu_xich_ha` | Dusk Sword by the Mountain Bridge | 4 | 492 | 8 labels `> 80c` (97c EN) & thin Lạc Hà debt politics → all labels `< 80c`, maple-wind scenes, Tô Vãn Chiếu / Phan Vật Hoa debt / Tông Thủ Tín / Tô Mộ Vân cameos, S1 rewards. |

### Batch 02 — Six 1200-Born Seeds & Act II Phase-2 Heroine Continuations 1–8 (`14` Stories · `47` Events)
| # | Story ID | EN Title | Ev | Avg VI | Key Weaknesses Caught → Key Upgrades Shipped |
|---|---|---|---:|---:|---|
| 15 | `story_seed_chuong_vu_cam` | Footsteps Under the Rain Pavilion | 3 | 558 | 9 labels `> 80c`, `Pingye` pinyin leak, C8 rank collision, identical S1 → `Bình Dã`, C8-clean Ung Thính Thiền role, Tưởng Lậu Thanh water clock, differentiated S1 payoffs. |
| 16 | `story_seed_sam_man_dang` | Emerald Cub in the Cedar Mist | 4 | 537 | 10 labels `> 80c`, identical S1, absent Thúy Vi elders → `<= 80c` labels, Ngu Lam Sơn / Cù Thúy Bách / Úy Thanh Diễm / Diệp Sương Ngải woven in, White Marten foreshadowing, split S1. |
| 17 | `story_seed_du_nguyet_giam` | Stray Moonlight on Hạo Nguyệt Hồ | 3 | 561 | Labels up to 104c, EN `Hạo Nguyệt Lake` drift, identical S1 → standardized `Hạo Nguyệt Hồ`, Kiều Nguyệt Châu / Đàm Thiềm Đăng / Tống Mặc Tinh echoes, Eclipse foreshadowing, split S1. |
| 18 | `story_seed_vuong_kim_tri` | Golden-Ink Seals on the Auction Floor | 4 | 524 | Heavy label bloat (105c VI), thin S3b outcomes, identical S1 → `<= 80c` labels, Khang Thiên Chùy Xích Kim stamps & Lạc Hà 1179 debt, deepened S3b, split S1 (trust vs finder's fee). |
| 19 | `story_seed_diep_suong_ngai` | Night Nectar on the Lingzhi Terraces | 3 | 565 | Labels up to 100c, rushed sick-house vigil, identical S1 → `<= 80c` labels, Mai Thủ Điền / Nghiêm Bạch Truật / Hứa Thải Điệp / Grand Pill Furnace, frost-moth foreshadowing, split S1. |
| 20 | `story_seed_ninh_da_dang` | Lantern at the Fogbound Ferry | 4 | 541 | Severe bloat (130c EN / 102c VI) & identical S1 → `<= 80c` labels, Yến Hồi Độ / Nhâm Độ Hàn / Đoan Mộc Thính river-world lore, 3-province lantern foreshadowing, split S1. |
| 21 | `story_her2_to_cam_loan` | Dance of Two Flames | 4 | 564 | Rushed Phase-2 climax, missing P1 callbacks, identical S1 → explicit P1 Phoenix Fan & cracked-bell callbacks, Phượng Minh elders + Tần Tuyết Cầm kiln echo, split S1 payoffs. |
| 22 | `story_her2_ve_tinh_han` | Vow Beneath the North Star | 3 | 645 | Clipped outcomes & missing P1 pine-nut cake callback → luminous starlight prose, P1 callbacks + Khuất Định Cương / Thẩm Trọng Bình / Biện Chấn Lôi, differentiated S1/S2 payoffs. |
| 23 | `story_her2_tan_tuyet_cam` | Duet on the Frozen String | 4 | 537 | Compressed midnight wit & missing P1 ginger-wine callback → explicit P1 callbacks, Thẩm Hàn Giang / Ôn Sa Ngọc / Cố Lăng Sương cameos, Tô Cẩm Loan echo, split S1 payoffs. |
| 24 | `story_her2_hua_thanh_dao` | Blossoms Beyond Three Centuries | 3 | 596 | Short kiln/root bodies & identical S1/S2 rewards → explicit P1 dawn-dew/3-watch callbacks, Đàm Tùng Lại / Bồ Hạnh Lâm / Tân Mặc Bách / Lâm Thúy Uyển, differentiated S1/S2. |
| 25 | `story_her2_tieu_lac_anh` | Crossing Blades at Dusk | 3 | 572 | Missing P1 left-shoulder hitch callback & identical S1/S2 → blazing dusk-cliff prose with P1 callbacks, Tô Vãn Chiếu / Quách Tiếp Vân / Cảnh Trường Thiên, split S1/S2 payoffs. |
| 26 | `story_her2_tham_tich_vu` | Beneath One Rain-Parasol | 3 | 615 | Very short S1/S2 (254c EN) & identical S1/S2 rewards → expanded noir-espionage rescue with P1 umbrella-cipher/Hứa Thanh Diêm callbacks, Mạnh Lưu Ly / Tống Hồng Tụ, split S1/S2. |
| 27 | `story_her2_lam_thuy_uyen` | Witness of the Spirit Grove | 3 | 564 | Short S2 (260c VI) & identical S1/S2 rewards → visceral Furnace Hall quota confrontation with P1 mist-leopard/deer callbacks, Úy Thanh Diễm vs Cù Thúy Bách law, split S1/S2. |
| 28 | `story_her2_ngu_tich_nguyet` | Twin Reflections in the Moon Mirror | 3 | 623 | Shortest batch body (251c VI) & identical S1/S2 → luminous eclipse crisis with P1 moon-tile/8-node callbacks, Thiều Lăng Ba / Lâm Chiếu Loan / Mục Tiềm Uyên, split S1/S2. |

### Batch 03 — Remaining Act II Heroine & Cross-Heroine Arcs + All Ten 20-Year Seed Sequels (`14` Stories · `48` Events)
| # | Story ID | EN Title | Ev | Avg VI | Key Weaknesses Caught → Key Upgrades Shipped |
|---|---|---|---:|---:|---|
| 29 | `story_her2_kim_ngoc_khe` | What the Golden Abacus Cannot Weigh | 3 | 564 | Hurried S2 (263c VI), absent Phan Vật Hoa, identical S1/S2 → lacquer-screen Phan Vật Hoa cameo, Khê Thanh Thôn noodle/hairpin callbacks, split `tu_vi` vs Thiên Bảo standing. |
| 30 | `story_her2_lang_hong_tieu` | One Cup of Plum Wine in Crimson Clouds | 3 | 595 | Abstract S2 (260c VI) & identical S1/S2 → storm-soaked Đào Hoa Thang banter, orphan-shrine & Tư Không Hạc Niên callbacks, split `tu_vi` vs `-6 tam_ma`. |
| 31 | `story_her2_cross_flame_sunset` | When Phoenix Flame Meets Sunset Edge | 4 | 604 | Zero direct dialogue & thin S3b (230c VI), unused left-shoulder scar → sharp Cẩm Loan / Lạc Anh banter, flame covering Lạc Anh's blind spot, Hoa Triêu Dương vs Tô Vãn Chiếu backdrop. |
| 32 | `story_her2_cross_star_rain` | North Star Against the Rain-Screen | 4 | 572 | No spoken parley (S2 249c VI), absent Doãn Ngọc Hành shadow, C6 `một tầng` → crisp jurisprudential vs rain-bell dialogue, C6-safe prose, S1 Thiên Xu standing differentiation. |
| 33 | `story_seed2_bach_ngung_lo` | The Cracked Celadon Cup Returns | 4 | 603 | Absent Sở Ngọc Hồ, templated hairpin-comb recap, thin S3b → Sở Ngọc Hồ watching over Jade Vessel Array, tactile 20-year celadon/chisel callbacks, S1 partial-success feedback. |
| 34 | `story_seed2_tham_chieu_anh` | Eclipse Beneath the Nine Stars | 4 | 582 | Duplicate S1 title, thin S3b (252c VI), C1 `kho luyện khí` → distinct S1 title, `bảo khố Thiên Xu`, 1196 burning orchard & Doãn Ngọc Hành foil, S1 feedback. |
| 35 | `story_seed2_do_thanh_tieu` | Pine-Scent Flute at the Elixir Kiln | 3 | 616 | Duplicate S1 title & absent Đàm Tùng Lại → distinct S1 title, Đàm Tùng Lại torch-passing beside Bồ Hạnh Lâm, emerald-stained fingertips & soot brazier callbacks, S1 feedback. |
| 36 | `story_seed2_trieu_xich_ha` | Seven Blades of the Evening Cloud | 4 | 568 | Duplicate S1 title, brisk S2/S3b, name-dropped Tô Vãn Chiếu → distinct S1 title, Tô Vãn Chiếu merchant pressure vs Nhan Tề Phi terrace, maple-leaf/chestnut callbacks, S1 feedback. |
| 37 | `story_seed2_chuong_vu_cam` | Rain That Tells No Lies | 3 | 587 | **Name drift `Đàm Văn Trung`**, duplicate S1 title → fixed to **`Đàm Vãn Chung`** (VI+EN), distinct S1 title, stone-violet eyes & Ung Thính Thiền cane echoes, S1 feedback. |
| 38 | `story_seed2_sam_man_dang` | The White Marten of the Deep Canopy | 3 | 584 | **Name drift `Lộ Dã Hương`**, EN typo `sprit-herb`, dup S1 title → fixed **`Lô Dã Hương`** & **`spirit-herb`**, distinct S1 title, healed-paw white marten & nose-scar callbacks. |
| 39 | `story_seed2_du_nguyet_giam` | Three Mirrors Under the Harvest Moon | 3 | 565 | Duplicate S1 title & dropped pearl-mark/clam-shell callbacks → distinct S1 title, clam-shell pearl-lime charts outpacing Doãn Ngọc Hành's tables, S1 feedback. |
| 40 | `story_seed2_vuong_kim_tri` | The Worth of an Unpriced Promise | 3 | 570 | Duplicate S1 title, offstage Phan Vật Hoa, vague keepsake → distinct S1 title, chipped age-11 brass indenture tally, live Phan Vật Hoa lattice test, S1 feedback. |
| 41 | `story_seed2_diep_suong_ngai` | Frost-Moths Over the Night Blossom | 3 | 584 | **Name drift `Lữ Niệm Hạ`**, dup S1 title, templated opening → fixed to **`Lữ Niệm Hà`** (VI+EN), distinct S1 title, winter-flood jade cocoon origin & western drought dew. |
| 42 | `story_seed2_ninh_da_dang` | The Ferry Lantern That Never Dims | 4 | 537 | Anachronism `ba tỉnh`, duplicate S1 title, rushed S2/S3b → canonical **`ba châu`**, distinct S1 title, scallion-noodle/teardrop-mole/snow-haired Yến Hồi Độ callbacks, S1 feedback. |

### Batch 04 — All Ten Act III Ensemble Sagas & First Three Act VI Arrival Stories (`13` Stories · `50` Events)
| # | Story ID | EN Title | Ev | Avg VI | Key Weaknesses Caught → Key Upgrades Shipped |
|---|---|---|---:|---:|---|
| 43 | `story_ens_prodigy_backstage` | Ten-Directions Prodigy: Backstage | 4 | 593 | Roll-call summaries without live dialogue & sparse failure feedback → crackling 5-prodigy exchanges with physical tells (iron tally, celadon bowl, bronze shard) & richer tribunal finales. |
| 44 | `story_ens_ice_fire_vein` | Ice and Flame: North-South Pact | 4 | 495 | Neutral exposition muting 3-heroine chemistry → crisp 3-way banter (Cẩm Loan wit, Tuyết Cầm sarcasm, Ngưng Lộ courage), forbidden warm cadence & living-rime tea reveal. |
| 45 | `story_ens_eclipse_altar` | Eclipse Night: Star-Pivot Altar | 4 | 484 | Passive 4-tier cast description & sparse S1 failures → live clash of imperial law (Tinh Hàn), street savvy (Dạ Đăng), razor math (Tịch Nguyệt), and eclipse balance (Chiếu Ảnh). |
| 46 | `story_ens_thirteen_pavilions` | League of Thirteen Pavilions | 4 | 505 | Static 6-delegate checklist & terse S3b (257c) → distinct spoken lines/props for all 6 middle-sect envoys, acoustic mirror trap + abacus rebuttal, resonant Charter vs Walkout endings. |
| 47 | `story_ens_scarlet_night_tide` | Scarlet Bean and Nightglow | 4 | 521 | **Canon gender error (male Đàm Dạ Hỏa in EN)** & abstract clash → feminine Đàm Dạ Hỏa across EN, razor 3-way unorthodox repartee (Hồng Tụ, Dạ Hỏa, Tịch Vũ) & deeper dawn finales. |
| 48 | `story_ens_southern_storm_sea` | Thunder Tide of Southern Sea | 3 | 583 | Unspoken storm salvage & absent Lâm Thúy Uyển in S3 → roaring squall dialogue, Phàn Kinh Đào thunder-pin grounding, Hạ Triều Dao vow, Lâm Thúy Uyển in person at quay tavern. |
| 49 | `story_ens_verdant_beast_pulse` | Ancient Roots & Beast Pulse | 3 | 516 | Blurred 5-warden cast & glossed 300-year vow → prickly Sầm Mạn Đằng vs Đỗ Thanh Tiêu pine-flute, fierce night-snare debate, distinct Sanctuary vs First-Bloom covenant reactions. |
| 50 | `story_ens_starfall_vault` | Cloud-Chart & Starfall Vault | 4 | 494 | Polite narration where Chử Xích Thiết never bellows → booming forge laugh, Tống Mặc Tinh 2-word star-ink notes, Vương Kim Tri counterfeit wax catch, Cù Vân Đồ mica tunnel spectacle. |
| 51 | `story_ens_autumn_lantern_banquet` | Autumn Banquet: Four Heroines | 4 | 514 | Zero spoken banter among 4 flagship heroines & terse finales (255c) → sparkling 4-way lakeside teasing, veiled political vulnerability, luminous spoken farewells. |
| 52 | `story_ens_century_promise` | Inheritors: A Century Promise | 4 | 527 | Epithet-heavy S1 roll-call & no live finale debate → moving 50-year growth callbacks for all 6 veterans, interlocking 6-pillar tremor, resonant Compact vs Open Horizon debate. |
| 53 | `story_arr_01_to_ngan_tuyet` | Silver Frost: Hoarfrost Veins | 4 | 524 | EN `(Bone Structure)` stat mismatch & muted generational clash → canonical `(Physique)`, compassionate hoarfrost vs Sở Hàn Y severity & Sở Ngọc Hồ's silent search for a healer heir. |
| 54 | `story_arr_02_tieu_thien_chi` | Seven Stars: Dial of the Frontier | 4 | 540 | EN `(Bone Structure)` & flat ward maintenance → canonical `(Physique)`, honest-decimal rebuke of Doãn Hi Hòa / Nhiếp Minh Tiễn / Doãn Ngọc Hành, spoken observatory vow. |
| 55 | `story_arr_03_chu_hoa_linh` | Gentle Ember: Phoenix Plume | 4 | 515 | **Canon gender error (female Du Diễm Ca in EN)** & `(Bone Structure)` → masculine Du Diễm Ca with chrysanthemum fan, canonical `(Physique)`, clash with Hoa Triêu Dương's conquering blaze. |

### Batch 05 — Remaining Five Act VI Arrival Stories & All Eight World-Era Sagas (`13` Stories · `48` Events)
| # | Story ID | EN Title | Ev | Avg VI | Key Weaknesses Caught → Key Upgrades Shipped |
|---|---|---|---:|---:|---|
| 56 | `story_arr_04_mai_nhu_suong` | Winter Plum: Three Honest Cuts | 3 | 460 | Short bodies (`< 305c`), name-dropped cast, generic confession → Cửu Khúc Xuyên river-ice craft, Trác Thiết Cán / Phó Ngạo Sương / barefoot Lăng Đạp Tuyết traits, laconic treaty-pin voice. |
| 57 | `story_arr_05_diep_hoang_ha` | Dusk-Glow Blade of Ngư Ca | 4 | 469 | **Out-of-character warm Tô Vãn Chiếu** & short 299c bodies → cool counting-ring Tô Vãn Chiếu beside sealed `Tử Điện`, Hình Lạc Nhạn & Tăng Vân Tiêu traits, copper twilight river scenes. |
| 58 | `story_arr_06_khang_kim_uyen` | Golden Eye: Thu Thủy Ledgers | 4 | 484 | **Critical bearded Phan Vật Hoa bug** & caricatured Khang Thiên Chùy → canonical grey-silk/red-gold-pin Phan Vật Hoa, protective furnace-master Khang Thiên Chùy, tactile jade-loupe craft. |
| 59 | `story_arr_07_le_tu_vu` | Storm-Violet: Eclipse Thunder | 4 | 474 | **Double canon error (female blade Ung Thính Thiền)** & flat Tower elders → blind male Ung Thính Thiền with 3-strings-missing qin, Mạnh Lưu Ly humming sword, Mạnh Dạ Vũ rain cloak. |
| 60 | `story_arr_08_nguyet_thanh_tra` | Moonlit Tea: Eve of the 1300s | 3 | 473 | Under-300c bodies & flat 1288 blight dread → pine-charcoal crab-eye kettle craft, burn-scarred Đới Tàm Nương, quail-egg pearl Kiều Nguyệt Châu, red-silk Nghê Hồng Đậu trust contrast. |
| 61 | `story_a5_01_celestial_observatory` | Celestial Ladder: Century Wonder | 4 | 486 | `Dao Diagram`, `Soul Sense`, sect drift, misleading no-check stat tags, 85c label → `Heavenly Pivot Sect`, `Đạo Đồ`, `Soul Strength`, honest climax labels, Thẩm Bắc Thần pole-star awe. |
| 62 | `story_a5_02_western_drought_rain` | Prayers for Rain: Western Drought | 4 | 517 | 2 labels `> 80c`, `Soul Sense`, bare S1 failures → labels `< 76c`, `Soul Strength`, parched salt-flat cinema, Viên Cô Yên / Sở Ngọc Hồ / Hạng Dạ Bôi / Nghiêm Linh Chi, sharper pill dilemma. |
| 63 | `story_a5_03_dynastic_wedding_intrigue` | Blades Under Wedding Lanterns | 4 | 512 | 4 severe label overflows (105c EN), `Soul Sense`, rushed S3/S4 (227c) → crisp 66–78c labels, `Soul Strength`, crimson canal-lantern intrigue & Phương Trực Ngôn's hushed moral tension. |
| 64 | `story_a5_04_phantom_night_market` | Ten Nights of the Phantom Market | 4 | 488 | **Canon gender error (male Đàm Dạ Hỏa in EN)**, 5 labels `> 80c`, `Soul Sense` → feminine Đàm Dạ Hỏa, labels `< 78c`, `Soul Strength`, green paper-lantern whisper-mask cinema. |
| 65 | `story_a5_05_thien_dia_awakening` | Heaven & Earth: First Awakening | 3 | 498 | 3 EN labels `> 80c` (89c), 48c EN title, interchangeable elders → title `< 40c`, labels `< 78c`, stooped Đàm Tùng Lại vs ink-stained Doãn Ngọc Hành, Sầm Mạn Đằng & Đỗ Thanh Tiêu details. |
| 66 | `story_a5_06_star_iron_crater` | Where Stars Fell: Star-Iron Crater | 4 | 490 | 3 labels `> 80c` (106c EN), `Soul Sense`, missed Cát Lưu Quang dry-seam secret → labels `< 76c`, `Soul Strength`, 400-year dry seam emotional payoff, boiling shallows & Tưởng Bách Luyện. |
| 67 | `story_a5_07_rogue_free_academy` | Free Academy: Unaffiliated Voice | 4 | 498 | 5 labels `> 80c` (88c EN), flat elder signatures, bare S1 failures → labels `< 78c`, Abbot Tống Tọa Vân / Đinh Phá Sơn / Mạc Vân Thư / Diệp Tố Quyên / Ninh Dạ Đăng visual signatures. |
| 68 | `story_a5_08_century_lanterns_epilogue` | Century Lanterns: Nine Provinces | 3 | 500 | 2 EN labels `> 80c` (89c), `Dao Diagram`, brief 259–316c epilogue → title `< 40c`, labels `< 76c`, `Đạo Đồ`, luminous 500–660c ten-thousand-lantern epilogue with barefoot Mạc Quy Khư. |

---

## 4. Cumulative Acts I–VI + Task 7 Living-World Totals

| Domain / Live Artifact | Cumulative Live Total | Notes |
|---|---:|---|
| **Authored Cast (`world_history.json`)** | **`1,993`** (`1,832` living, `161` historical/dead) | `50` sects (`7` Great + `43` Middle), `2,396` authored ties (`50/50` sects), `1,009` pre-1200 chronicles |
| **Scripted World Events (`world_scripted_events.json`)** | **`168` events / `504` branches** | Full 150-year horizon (`Y1200–Y1350`); `168/168` fired in live 150-year probe |
| **Autonomous Cast Life (`cast_life_events.json`)** | **`66` featured · `16` timed arrivals · `60` scenarios · `12` courtships (`36` stages)** | `24` Act VI deep-weave scenarios + `4` next-gen courtships (`court_09..12`) integrated & verified |
| **Multi-Stage Storylines (`events_stories.json`)** | **`160` stories / `371` events (`531` VI · `531` EN)** | **`68` stories / `243` events / `311` EN records** upgraded by Task 7 Neon-High polish pass |
| **Interactive Event Hooks (`events_hooks.json`)** | **`573` templates** | Includes `+12` Act VI deep-weave hooks (`ev_a6_cl_01..12`) |
| **Quest Templates (`quest_templates.json`)** | **`66` templates** | Includes `+12` Act VI era-connected quests (`qt_a6_01..12`) |
| **Bilingual Dialogue & Rumors (`npc_dialogue_lines.json`)** | **`90` `person_lines` · `120` `world_flag_lines` · `66` `bond_lines` · `80` `regional_rumours`** | `4` rumors per region across all `20/20` regions (`20/20` live-unlocked dynamic era rumors) |
| **Installed Cast Portraits** | **`2,102`** (`0` orphans) | Acts I–VI complete; `$0.00` Task 7 API spend |

---

## 5. Full Serial Verification Matrix (All Gates Green)

| Gate | Command / Tool | Result | Exact Observed Metrics |
|---|---|---|---|
| **1. Task 7 Idempotent Merger** | `python -I tools/design/world/merge_task7_story_polish_2026_12_05.py` (Run 1 + Run 2) | **PASS** | `68` stories / `243` events / `311` EN records upgraded in place (`160/371/531/531` unchanged); `100%` flag preservation (`331 set`, `147 has`, `68 fail`, `0` dropped); **Run 2 = `0` byte diffs** across all 3 files. |
| **2. L10n CI + Glossary C1–C10 + Godot `font_check.gd`** | `python -I tools/l10n/run_l10n_ci.py` | **PASS** | `C_ui(vi/en)=1.0000/1.0000` (`3,798` keys), `C_data_P0=1.0000/1.0000` (`11,596` recs), `C_data_P1=1.0000/1.0000` (`7,061` recs), `K_collision=0`, `world_history_bare_hv=0/1,009`, `data_bin_l10n_bytes=0`, `preset1_ok=True`, **`G_tofu=0`**, `H_ratio=[1.4375, 1.5000]`, **`bbox_clips=0`**, **`violations=0`**. |
| **3. Compendium Verification** | `python -I tools/site/verify_site.py` | **PASS** | **`29/29 PASS`** (`0` failures; `4,476` files, `752.90 MB`, `5,050` deep-link search entries, WASM & EntityTooltip checks green). |
| **4. Full GdUnit4 Regression Suite** | `python -I tools/run-tests-balanced.py --all --jobs 10` + `--isolate` | **PASS** | **`355/355` units / `2,793/2,793` cases (`83/83` buckets, `0` errors, `0` failures, `0` orphans, `0` test edits)** — `81/83` green immediately (`400.2 s`, `9.16x`); both 10-way CPU-contention timing assertions (`step13b_and_world_ticker_test.gd` `20.48 ms` vs `20.0 ms`, `refining_success_fuel_knapsack_test.gd` `1.003`/`1.175 ms` vs `1.0 ms`) passed cleanly in `--isolate` (`8/8` in `26.7 s`, `5/5` in `8.7 s`). |
| **5. 150-Year Acts I–VI Deep-Weave Probe** | `probe_act6_deep_weave_150y.gd` (seed `101`, `1200 → 1350`) | **PASS** | **`PROBE VERDICT: PASS`** (`90.7 s`) — `168/168` scripted events (`0` missed/skipped), `16/16` arrivals (`0` issues), `57/60` scenarios / `87` fires (`34/36` Act IV + `23/24` Act VI; `0` token errors), `12/12` courtships to Stage 3 `dao_lu` (incl. `4/4` Act VI `court_09..12`), `90/90` `person_lines` + `66/66` `bond_lines` + `80/80` `regional_rumours` (`20/20` dynamic live) + `120/120` `world_flag_lines` (`99` live, `0` token errors), `7/7` great sects active, `s1` Y1260 `thriving` (`treasury 121,708.8`, `0` wars), `d_scale_in_band=true`, `|gap|_max = 5.143e-7` (`rel = 1.575e-13`). |
| **6. 60-Year 2-Seed Macro Balance Probe** | `world_sim.gd --years 60 --ratings off --out none --json` (seeds `101`, `202`) | **PASS** | **Seed `101`:** `133.75 ms/season`, `7/7` great sects `thriving` (`0` collapses), `s1` `thriving` (`124,954.8`, `0` wars), `d_scale_in_band=true`, `|gap|_max = 4.598e-7`, `ac_re_37=0`, `hoard=0`. **Seed `202`:** `132.61 ms/season`, `7/7` great sects `thriving` (`0` collapses), `s1` `thriving` (`113,899.2`, `0` wars), `d_scale_in_band=true`, `|gap|_max = 4.298e-7`, `ac_re_37=0`, `hoard=0`. |
| **7. Headless UI Crawler** | `crawl_ui.gd` → `production/qa/evidence/task7-polish-2026-12-05/ui-crawl-task7-2026-12-05.json` | **PASS** | **`632` screens visited**, **`runtime_findings=0`**, **`raw_l10n_key=0`**, **`orphan_delta=0`** (`36` expected `placeholder_art` tooltips on rankings). |
| **8. Fresh Windows Release Export & Dual Serial Boot** | `--import` → `--export-release "Windows Desktop"` → serial boot of `.exe` & `.console.exe` | **PASS** | `--import` `exit 0` (`17.62 s`); `--export-release` `exit 0` (`51.06 s`); `TenThousandDaos.exe --headless --quit-after 5` `exit 0` (`13.09 s`); `TenThousandDaos.console.exe --headless --quit-after 5` `exit 0` (`15.57 s`); zero script, PCK, or GDExtension errors. |

### Windows Release Export Artifacts (`build/windows/`, `2026-12-05`)
| File | Exact Size (Bytes) | Timestamp |
|---|---:|---|
| `build/windows/TenThousandDaos.exe` | `109,212,160` | `2026-12-05 18:03:39` |
| `build/windows/TenThousandDaos.console.exe` | `188,928` | `2026-12-05 18:03:39` |
| `build/windows/TenThousandDaos.pck` | `2,200,678,293` | `2026-12-05 18:04:15` |
| `build/windows/fight_core.windows.template_release.x86_64.dll` | `2,016,256` | `2026-12-05 18:04:15` |
| `build/windows/world_core.windows.template_release.x86_64.dll` | `834,560` | `2026-12-05 18:04:15` |

---

## 6. Key Files Created / Updated in Task 7 Final Lane
- Merger: `tools/design/world/merge_task7_story_polish_2026_12_05.py`
- Upgraded Live Story & L10n Data: `assets/data/events_stories.json`, `assets/data/l10n/vi/events_stories.json`, `assets/data/l10n/en/events_stories.json`
- UI Crawl Evidence: `production/qa/evidence/task7-polish-2026-12-05/ui-crawl-task7-2026-12-05.json`
- Final Report & Session Checkpoint: `production/qa/task7-story-polish-2026-12-05.md`, `production/session-state/active.md`
- Fresh Windows Release Build: `build/windows/TenThousandDaos.{exe,console.exe,pck}`
