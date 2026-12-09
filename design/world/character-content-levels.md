# Standardized Character Content Levels (0–10)

> **Status:** Approved & Enforced · **Single Source of Truth:** `tools/design/world/assign_content_levels.py`
> **Target Data:** `assets/data/world_history.json` (`2,015` authored entries: `1,833` living people, `161` historical/dead figures, `21` spirit beasts)

---

## 1. Overview & Locked Design Principles

Every character in *Ten Thousand Daos* is classified on a **standardized 0–10 Content Level scale** so designers, writers, QA, and the Character Compendium can inspect authoring completeness at a glance without guesswork.

1. **Strict Cumulative Checklist (Zero Opaque Float Scores):**
   Levels `1..10` are determined strictly by explicit, inspectable `[x] / [ ]` gates across **5 Design Axes**. A character achieves Level `N` if and only if they pass **all** gates at Levels `1..N`. No weighted float scores or hidden tie-breakers exist. Every character's structured `checklist` (`Levels 1..10`) and `next_level_gaps` (the exact unchecked boxes blocking `level + 1`) are exported directly by `tools/design/world/assign_content_levels.py`.
2. **Level 0 Reserved for Procedural World-Fill:**
   Level `0` (`Unauthored / Chưa biên soạn`) is reserved strictly for unauthored procedural cultivators generated at world start (`3,167` NPCs, outside `world_history.json`). Every entry inside `assets/data/world_history.json` receives an integer `content_level` in `1..10`.
3. **Option A — True Gold Standard for Level 10:**
   Level `10` (`Complete Flagship / Nhân Vật Hạt Nhân`) requires **Death / Aftermath Reactivity** (`death_reactivity >= 1`: death-reactive `world_flag_lines` or an authored post-death story/SWE branch). Today `0` characters reach Level `10` (`tham_chieu_anh` sits at Level `9` with **1 unchecked box** remaining for Level `10`: `lv10_death_reactivity`), keeping Level `10` an honest production target rather than grading on a curve.
4. **Shared 0–10 Scale Across Living, Historical/Dead, and Spirit Beasts:**
   Living cultivators (`1,833`), dead historical figures (`161`), and spirit beasts (`21`) share the same 0–10 rubric. Historical figures naturally top out at **Level 4** (`4+` chronicle/place-lore entries) because Level `5` requires a living character with personal dialogue; spirit beasts naturally sit at **Level 3–4** (all `21` currently pass Level `3` via `owner_id` + `backstory` + `bond`).
5. **Timed Arrivals Tracked Separately:**
   The `16` `timed_arrivals` defined in `assets/data/cast_life_events.json` spawn dynamically after world start and do not reside in `assets/data/world_history.json`. They are tracked separately outside the `2,015` static roster entries (and will join the static audit if ever promoted into `world_history.json`).

---

## 2. The Five Design Axes

| Axis ID | English | Vietnamese | What It Measures |
|---|---|---|---|
| `identity_lore` | **Identity & Lore** | **Danh Tính & Điển Tích** | Roster identity, portrait, build/record, gloss, ties, chronicle events, place/province lore, custom Dao, signature gear, interiority (`wants` + `secret`) |
| `voice_interactivity` | **Voice & Interactivity** | **Lời Thoại & Tương Tác** | Personal dialogue verbs (`greet`, `news`), `bond_lines`, custom talk `event_templates`, quests, hooks, courtship, romance arcs, 3-phase portraits, reactive chatter |
| `storyline_depth` | **Storyline Depth** | **Chiều Sâu Cốt Truyện** | Primary stories linked via `story.stages` to exact event beats, player choices, and world flags |
| `world_fate_impact` | **World & Fate Impact** | **Tác Động Thế Cục & Vận Mệnh** | Player-steerable Scripted World Events (SWEs), world & life mutations, CastLife scenarios, courtship arcs, broad `world_flag_lines` reactivity |
| `mortality_aftermath` | **Mortality & Aftermath** | **Sinh Tử & Hậu Sự** | Authored world/cast reactivity if the character dies (death-reactive `world_flag_lines`, `person_alive: false` / `requires_dead` branches, or non-fail `on_scope_death` handlers) |

---

## 3. Data Sources & Signals Scanned (13 Sources)

`tools/design/world/assign_content_levels.py` scans **9 core authoring sources** plus **4 world-weaving lore/item sources**:

### Core Sources (9)
| # | Source Path | Live Records | Signals Extracted |
|---|---|---|---|
| 1 | `assets/data/world_history.json` | `1,994` people (`1,833` living, `161` dead), `21` beasts, `1,833` builds, `2,398` ties, `1,011` events, `34` legendaries | Identity, `gloss`, `wants`, `secret`, `record`, beast `owner_id`/`backstory`/`bond`/`combat`, `tie_count`, `chronicle_events`, `legendary_items_held`, `canonical_dao`, `scripted_dao`, `named_gear_count` |
| 2 | `assets/portraits/cast/*.webp` | `2,103` files | `portrait_count` (base `<key>.webp` + multi-phase `__p1`/`__p2` variants; `>= 3` counts as `portrait_3phase` interactivity pillar) |
| 3 | `assets/data/npc_dialogue_lines.json` | `551` `person_lines`, `200` `bond_lines`, `310` `world_flag_lines`, `240` `regional_rumours` | `dialogue_verbs` (`greet`, `news`), `person_lines_count`, `bond_lines_count`, `world_flag_lines_count`, `regional_rumours_count`, `death_wfl` |
| 4 | `assets/data/events_stories.json` | `330` stories, `1,076` events (1:1 via `story.stages[*].event_id`) | `stories_primary`, `stories_secondary`, `story_beats`, `story_choices`, `story_flags` (unique world-scoped flags), `romance_stories` (`story_dl_`/`story_her_`/`story_her2_`/`story_seed2_` or `tie_add: dao_lu`), `death_story_branches` |
| 5 | `assets/data/events_hooks.json` | `845` templates | `hooks_count` (cast key in `conditions` or `npc.key`) |
| 6 | `assets/data/world_scripted_events.json` | `242` SWEs (`726` branches) | `swe_primary`, `swe_secondary`, `swe_steerable` (`>= 2` branches with `requires_flags`/`forbidden_flags`), `swe_world_mutations`, `swe_life_mutations`, `death_swe_branches` |
| 7 | `assets/data/cast_life_events.json` | `246` featured, `154` scenarios, `12` courtships (`16` timed arrivals tracked separately) | `cle_featured`, `cle_scenarios`, `cle_courtships` |
| 8 | `assets/data/quest_templates.json` | `217` templates | `quests_count` (slots bound via `bind: "cast_key"`) |
| 9 | `assets/data/events_templates.json` | `194` templates | `event_templates_count` (custom talk templates naming `cast_keys`) |

### World-Weaving Sources (4)
| # | Source Path | Live Records | Signals Extracted |
|---|---|---|---|
| 10 | `assets/data/items_named.json` | `666` named items (`485` held by exact cast keys) | `items_named_held` (exact `holder == cast_key` match) |
| 11 | `assets/data/items_sets.json` | `166` sets (`104` mentions across `94` cast) | `items_sets_mentions` (cast name lore ties in `name` / `story`) |
| 12 | `assets/data/world_place_lore.json` | `1,494` places (`215` mentions across `112` cast) | `place_lore_mentions` (cast name mentions in `lore` / `history` / `look`) |
| 13 | `assets/data/world_provinces.json` | `705` provinces (`45` mentions across `40` cast) | `province_lore_mentions` (cast name mentions in province `lore` and nested place `lore` / `look`) |

> **Collision-Safe Name Scanning:** Free-text scans across `items_sets.json`, `world_place_lore.json`, and `world_provinces.json` match whole-word Unicode boundaries and exclude cast/beast names that collide with known place, province, or sect names (currently preventing two beast names, `Thanh Điền` and `Xích Quan`, from falsely matching the town/province `Thanh Điền Trấn`).

### Derived Integer Aggregates
- `lore_entries` = `chronicle_events + place_lore_mentions + province_lore_mentions`
- `signature_items` = `items_named_held + named_gear_count + legendary_items_held + items_sets_mentions`
- `interactivity_pillars` (`0..7`) = count of satisfied pillars from `{bond_lines >= 1, quests >= 1, hooks >= 1, event_templates >= 1, cle_courtships >= 1, romance_stories >= 1, portrait_count >= 3}`
- `death_reactivity` = `death_wfl + death_story_branches + death_swe_branches`

---

## 4. Exact Cumulative Checklist Gates (Levels 0–10)

Each level requires **all previous levels** plus every gate listed below.

### Level 0 — Unauthored (`Chưa biên soạn`)
- Procedural world-fill cultivator generated at world start (`3,167` NPCs, outside `world_history.json`).

### Level 1 — Roster Stub (`Hồ Sơ Sơ Khai`)
- `lv1_roster_stub` *(Identity & Lore)*: Authored entry in `world_history.json` with `name`, `role`/`species`, custom portrait (`portrait_count >= 1`), and base build (`cast_builds`), historical `record`, or spirit beast `combat` profile.

### Level 2 — Connected Cast (`Nhân Vật Cơ Bản`)
- `lv2_gloss` *(Identity & Lore)*: Non-empty authored `gloss`.
- `lv2_world_anchor` *(Identity & Lore)*: `tie_count >= 1` **OR** `lore_entries >= 1` **OR** (spirit beast with `owner_id` + `backstory`).

### Level 3 — Textured Cast (`Nhân Vật Có Nét`)
- `lv3_extra_craft` *(Identity & Lore)*: At least one craft signal beyond the base card:
  - `tie_count >= 3`, **OR**
  - custom `canonical_dao` / `scripted_dao`, **OR**
  - `signature_items >= 1` (`items_named.holder`, `named_gear_count`, `legendary_items_held`, or `items_sets` mention), **OR**
  - `lore_entries >= 2`, **OR**
  - spirit beast `backstory` + `bond`, **OR**
  - any dialogue / `wants` / `secret` / SWE / CastLife / story / hook / quest / custom-talk touchpoint.

### Level 4 — Profiled / Chronicled (`Có Chiều Sâu`)
- `lv4_interiority_or_legacy` *(Identity & Lore)*: (`has_wants` AND `has_secret`) **OR** `person_lines.greet` **OR** `lore_entries >= 4` *(natural ceiling for dead historical legends)*.

### Level 5 — Voiced Interactive (`Có Lời Thoại`)
- `lv5_living` *(Identity & Lore)*: Living character (`kind == "living"`).
- `lv5_full_profile` *(Identity & Lore)*: Complete interior profile (`has_wants` AND `has_secret`).
- `lv5_personal_dialogue` *(Voice & Interactivity)*: `greet` **AND** at least one of: `news`, `bond_lines >= 1`, `event_templates >= 1`, `stories_primary >= 1`, or `swe_primary >= 1`.

### Level 6 — Active World Cast (`Nhân Vật Hoạt Động`)
- `lv6_active_system` *(Storyline Depth)*: `1+` active narrative system:
  - `stories_primary >= 1`, **OR**
  - `swe_steerable >= 1`, **OR**
  - `cle_scenarios >= 2`, **OR**
  - `cle_courtships >= 1`, **OR**
  - (`bond_lines >= 1` AND (`hooks >= 1` OR `quests >= 1` OR `world_flag_lines >= 2`)).

### Level 7 — Storied Cast (`Nhân Vật Nổi Bật`)
- `lv7_playable_storyline` *(Storyline Depth)*: `stories_primary >= 1` AND `story_beats >= 3` AND `story_choices >= 6` (linked via `story.stages`).
- `lv7_second_pillar` *(World & Fate Impact)*: `swe_steerable >= 1` **OR** `cle_scenarios >= 1` **OR** `cle_courtships >= 1` **OR** `bond_lines >= 1` **OR** `hooks >= 1` **OR** `quests >= 1` **OR** `event_templates >= 1` **OR** `world_flag_lines >= 3` **OR** `regional_rumours >= 2`.

### Level 8 — Multi-Arc & Consequential (`Nhân Vật Quan Trọng`)
- `lv8_multi_arc_or_fate` *(Storyline Depth)*:
  - **Multi-arc storyline:** `stories_primary >= 2`, `story_beats >= 8`, `story_choices >= 20`; **OR**
  - **Major fate steerer:** `swe_steerable >= 2`, `story_beats >= 4`, `story_choices >= 12`.
- `lv8_cast_life` *(World & Fate Impact)*: `cle_scenarios >= 2` **OR** `cle_courtships >= 1`.
- `lv8_world_reactivity` *(Voice & Interactivity)*: `world_flag_lines >= 3` **OR** `regional_rumours >= 2` **OR** `bond_lines >= 1`.

### Level 9 — Pillar Character (`Nhân Vật Trụ Cột`)
- `lv9_story_engine` *(Storyline Depth)*: `stories_primary >= 3`, `story_beats >= 10`, `story_choices >= 28`, `story_flags >= 2`.
- `lv9_swe_engine` *(World & Fate Impact)*: `swe_steerable >= 2`.
- `lv9_cle_engine` *(World & Fate Impact)*: `cle_scenarios >= 3` **OR** `cle_courtships >= 1`.
- `lv9_interactivity_pillars` *(Voice & Interactivity)*: `interactivity_pillars >= 2`.
- `lv9_reactive_chatter` *(Voice & Interactivity)*: `world_flag_lines >= 5` **OR** `world_flag_lines + regional_rumours >= 5`.

### Level 10 — Complete Flagship (`Nhân Vật Hạt Nhân`)
- `lv10_sprawling_storyline` *(Storyline Depth)*: `stories_primary >= 4`, `story_beats >= 15`, `story_choices >= 50`, `story_flags >= 4`.
- `lv10_swe_steerable` *(World & Fate Impact)*: `swe_steerable >= 3`.
- `lv10_full_voice_intimacy` *(Voice & Interactivity)*: `has_greet` AND `has_news` AND `bond_lines >= 1`.
- `lv10_interactivity_pillars` *(Voice & Interactivity)*: `interactivity_pillars >= 3`.
- `lv10_world_flag_lines` *(World & Fate Impact)*: `world_flag_lines >= 7`.
- `lv10_death_reactivity` *(Mortality & Aftermath)*: `death_reactivity >= 1` (death-reactive `world_flag_lines` OR authored death-aftermath story/SWE branch).

---

## 5. Live Distribution Across the World

Snapshot computed directly from `assets/data/world_history.json` (`2,015` authored cast) + `3,167` procedural world-start NPCs (`5,182` total world-start cultivators/beasts; `16` `timed_arrivals` tracked separately in `cast_life_events.json`):

| Lv | Name (EN) | Name (VI) | Living | Dead | Beast | Total | % of Authored | Tier A | Tier B | Tier C | Other |
|---:|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **0** | Unauthored | Chưa biên soạn | 3,167 | 0 | 0 | **3,167** | *(outside WH)* | — | — | — | — |
| **1** | Roster Stub | Hồ Sơ Sơ Khai | 221 | 47 | 0 | **268** | 13.3% | 0 | 23 | 245 | 0 |
| **2** | Connected Cast | Nhân Vật Cơ Bản | 881 | 54 | 0 | **935** | 46.4% | 1 | 42 | 892 | 0 |
| **3** | Textured Cast | Nhân Vật Có Nét | 199 | 39 | 21 | **259** | 12.9% | 2 | 28 | 200 | 29 |
| **4** | Profiled / Chronicled | Có Chiều Sâu | 29 | 21 | 0 | **50** | 2.5% | 9 | 2 | 29 | 10 |
| **5** | Voiced Interactive | Có Lời Thoại | 234 | 0 | 0 | **234** | 11.6% | 30 | 202 | 2 | 0 |
| **6** | Active World Cast | Nhân Vật Hoạt Động | 130 | 0 | 0 | **130** | 6.5% | 64 | 66 | 0 | 0 |
| **7** | Storied Cast | Nhân Vật Nổi Bật | 85 | 0 | 0 | **85** | 4.2% | 61 | 24 | 0 | 0 |
| **8** | Multi-Arc & Consequential | Nhân Vật Quan Trọng | 47 | 0 | 0 | **47** | 2.3% | 36 | 11 | 0 | 0 |
| **9** | Pillar Character | Nhân Vật Trụ Cột | 7 | 0 | 0 | **7** | 0.3% | 6 | 1 | 0 | 0 |
| **10** | Complete Flagship | Nhân Vật Hạt Nhân | 0 | 0 | 0 | **0** | 0.0% | 0 | 0 | 0 | 0 |
| **1–10** | **Authored Total** | **Tổng Biên Soạn** | **1,833** | **161** | **21** | **2,015** | **100.0%** | **209** | **399** | **1,368** | **39** |

---

## 6. Main Cast Comparison Summary

### 6.1 All Level 9 — Pillar Characters (`7`) & Exact Gaps to Level 10

| Character | Key | Realm | Tier | Heroine | Stories (Beats / Choices / Flags) | Steerable SWEs (World / Life Muts) | CastLife (Scen / Court) | Voice & Bond | WFL / Rumours | Pillars | Unchecked Boxes for Lv 10 |
|---|---|---|---:|:---:|---|---:|---:|---|---:|---:|---|
| **Thẩm Chiếu Ảnh** | `tham_chieu_anh` | `truc_co` | A | Yes | `7` (`35b / 130c / 15f`) | `4` (`28w / 67l`) | `5 / 1` | `greet+news`, `bl=1` | `9 / 4` | `6` | **`1`:** `lv10_death_reactivity` |
| **Bạch Ngưng Lộ** | `bach_ngung_lo` | `luyen_khi` | B | Yes | `3` (`11b / 38c / 6f`) | `4` (`25w / 68l`) | `3 / 1` | `greet+news`, `bl=1` | `7 / 1` | `5` | **`2`:** `lv10_sprawling_storyline`, `lv10_death_reactivity` |
| **Sở Ngọc Hồ** | `so_ngoc_ho` | `nguyen_anh` | A | No | `4` (`17b / 52c / 4f`) | `4` (`32w / 0l`) | `5 / 0` | `greet` only, `bl=0` | `11 / 5` | `2` | **`3`:** `lv10_full_voice_intimacy`, `lv10_interactivity_pillars`, `lv10_death_reactivity` |
| **Mạnh Dạ Vũ** | `manh_da_vu` | `nguyen_anh` | A | No | `3` (`12b / 35c / 2f`) | `4` (`35w / 0l`) | `6 / 0` | `greet+news`, `bl=1` | `16 / 2` | `2` | **`3`:** `lv10_sprawling_storyline`, `lv10_interactivity_pillars`, `lv10_death_reactivity` |
| **Tô Cẩm Loan** | `to_cam_loan` | `ket_dan` | A | Yes | `8` (`39b / 143c / 17f`) | `2` (`19w / 21l`) | `3 / 0` | `greet+news`, `bl=1` | `5 / 5` | `2` | **`4`:** `lv10_swe_steerable`, `lv10_interactivity_pillars`, `lv10_world_flag_lines`, `lv10_death_reactivity` |
| **Hàn Tử Ngưu** | `han_tu_nguu` | `hoa_than` | A | No | `3` (`12b / 37c / 2f`) | `2` (`14w / 0l`) | `6 / 0` | `greet` only, `bl=2` | `13 / 4` | `2` | **`5`:** story, SWE, `news`, pillars, death |
| **Mạc Quy Khư** | `mac_quy_khu` | `hoa_than` | A | No | `3` (`11b / 29c / 2f`) | `2` (`12w / 0l`) | `6 / 0` | `greet` only, `bl=0` | `11 / 4` | `2` | **`5`:** story, SWE, `news+bond`, pillars, death |

### 6.2 Nearest Level 9 Candidates (Level 8 Characters with Exactly 1 Unchecked Box)

Eight Level `8` characters are **one gate away** from Level `9`:

| Character | Key | Realm | Heroine | Current Profile | Single Blocking Gate for Lv 9 |
|---|---|---|:---:|---|---|
| **Vệ Tinh Hàn** | `ve_tinh_han` | `nguyen_anh` | Yes | `5` st (`20b/67c/8f`), `1` SWE, `7` CLE, `11` WFL, `2` pil | `lv9_swe_engine` (`1/2` steerable SWEs) |
| **Triệu Xích Hà** | `trieu_xich_ha` | `luyen_khi` | Yes | `4` st (`17b/62c/7f`), `3` SWE, `5/1` CLE, `5` pil | `lv9_reactive_chatter` (`wfl=2, rr=1 -> 3/5`) |
| **Hứa Thanh Đào** | `hua_thanh_dao` | `nguyen_anh` | Yes | `5` st (`16b/54c/7f`), `1` SWE, `6` CLE, `5` WFL+rr, `2` pil | `lv9_swe_engine` (`1/2` steerable SWEs) |
| **Đàm Tùng Lại** | `dam_tung_lai` | `nguyen_anh` | No | `4` st (`16b/53c/4f`), `5` SWE, `8` CLE, `17` WFL | `lv9_interactivity_pillars` (`1/2`: quests only) |
| **Thẩm Bắc Thần** | `tham_bac_than` | `nguyen_anh` | No | `3` st (`12b/35c/5f`), `3` SWE, `3` CLE, `5` WFL | `lv9_interactivity_pillars` (`1/2`: bond_lines only) |
| **Vương Kim Tri** | `vuong_kim_tri` | `luyen_khi` | Yes | `3` st (`10b/35c/5f`), `3` SWE, `5` CLE, `3` pil | `lv9_reactive_chatter` (`wfl=2, rr=1 -> 3/5`) |
| **Thôi Khinh Hồng** | `thoi_khinh_hong` | `hoa_than` | No | `2` st (`9b/25c/5f`), `2` SWE, `8` CLE, `14` WFL, `2` pil | `lv9_story_engine` (`2/3` stories, `9/10` beats, `25/28` choices) |
| **Thang Vô Tạ** | `thang_vo_ta` | `ket_dan` | No | `2` st (`8b/24c/2f`), `2` SWE, `1/1` CLE, `6` WFL, `3` pil | `lv9_story_engine` (`2/3` stories, `8/10` beats, `24/28` choices) |

### 6.3 Cohort Summaries
- **Hóa Thần (`3` living):** `2` at Lv 9 (`han_tu_nguu`, `mac_quy_khu`) and `1` at Lv 8 (`thoi_khinh_hong`, 1 story away from Lv 9).
- **Nguyên Anh (`40` living):** `2` at Lv 9 (`so_ngoc_ho`, `manh_da_vu`), `17` at Lv 8, `19` at Lv 7, `1` at Lv 6 (`tham_trung_binh`), `1` at Lv 5 (`to_duong_chi`).
- **Heroines (`22` canonical Hồng Nhan):** `3` at Lv 9 (`tham_chieu_anh`, `bach_ngung_lo`, `to_cam_loan`), `12` at Lv 8, `2` at Lv 7 (`ha_trieu_dao`, `lang_hong_tieu`), `5` at Lv 6 (`hua_thai_diep`, `yen_thinh_dang`, `lieu_binh_lan`, `mac_van_thu`, `ly_hong_sa` — each awaiting a primary story to reach Lv 7).
- **Historical / Dead Figures (`161`):** `47` at Lv 1, `54` at Lv 2, `39` at Lv 3, `21` at Lv 4. Top chronicled legends include `ngo_the_dong` (`23` lore entries), `pho_tieu_tuong` (`22`), `chung_hoai_cuc` (`20`), `nhan_co_vu` (`18`), `tan_ngung_suong` (`18`), `ky_tung_an` (`13`), and `phung_yen_ha` (`13`).
- **Spirit Beasts (`21`):** All `21` currently sit at Lv 3 (`owner_id` + `gloss` + `backstory` + `bond` + `combat` + custom portrait); `dap_van` also carries a lore tie in `items_sets.json` (`mv-horse-lord`).

---

## 7. Tooling & Compendium Integration

```bash
# Recompute and write content_level (1..10) into assets/data/world_history.json
python -I tools/design/world/assign_content_levels.py --write

# Verify zero drift between computed checklist levels and world_history.json (CI gate)
python -I tools/design/world/assign_content_levels.py --check

# Print full 0-10 distribution tables, Lv 9-10 roster, Heroine/Realm/Dead/Beast audits
python -I tools/design/world/assign_content_levels.py --report
```

### Exported Python API (`tools/design/world/assign_content_levels.py`)
- `DESIGN_AXES`: tuple of the 5 Design Axes (`id`, `name_en`, `name_vi`).
- `CONTENT_LEVEL_RUBRIC` / `CONTENT_LEVEL_BY_NUM`: bilingual EN/VI rubric with `level`, `name_en`, `name_vi`, `desc_en`, `desc_vi`, `gate_summary_en`, `gate_summary_vi` for `0..10`.
- `PROCEDURAL_WORLD_START_COUNT`: `3167`.
- `compute_cast_content_metrics(repo_root)`: returns `dict[cast_key, metrics]` where each character dict contains all raw signal counts plus:
  - `content_level`: `int` (`1..10`)
  - `checklist`: `list[{level, passed, level_gates_passed, gates: list[{id, axis, label_en, label_vi, passed, detail}]}]`
  - `next_level_gaps`: `list[{id, axis, label_en, label_vi, passed, detail}]` (unchecked gates blocking `content_level + 1`; empty if `content_level == 10`)
