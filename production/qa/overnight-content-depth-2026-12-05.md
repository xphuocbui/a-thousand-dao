# Overnight Content Depth Pass — Morning Report (2026-12-05)

**Campaign Title:** *Chronicle of the New Era: Seeds of the Ten Directions & Beauties of the Continent* (*Tân Kỷ Nguyên Lục: Thập Phương Tân Tú & Hồng Nhan Đại Lục*)  
**Date:** 2026-12-05  
**Scope:** Multi-lane overnight content expansion, new living-world & life-phase portrait engine systems, portrait generation & visual QC, compendium/L10n/font sync, full regression verification, and fresh Windows release build.  
**Working Tree Status:** Verified green, uncommitted (ready for morning review & selective commit; `design/audio/` and `prototypes/audio/` strictly untouched).

---

## 1. Executive Summary & Grand Direction

### Mission & Grand Direction
Prior to this pass, the continent of *Ten Thousand Daos* (*Vạn Đạo Trường Sinh*) had a deep historical foundation (`1,784` living cast, `979` pre-1200 chronicle events, `92` stories, `395` interactive hooks), but lacked two vital living-world pillars for long-horizon playthroughs (`1200–1270+`):
1. **A rising generation that ages and matures alongside the player** — `16` teenage prodigies (*Hạt Giống Thiên Kiêu*, born `1181–1185`) who begin at Qi Condensation / early Foundation Establishment and visibly grow across 60+ years of play through `3` painted life-phase portraits (`p0` youth → `__p1` prime/Core → `__p2` elder/transcendent) and `32` timed scripted milestones.
2. **A memorable, romance-ready cast of continental heroines** — `16` distinct female cultivators (*Hồng Nhan Đại Lục*) spanning every major sect and unaligned paths, each backed by rivalry sparks, trust thresholds, Dao Companion (*Đạo Lữ*) hooks, authored stories/events, and `4` younger heroines who visibly ascend into Core Formation (`__p1` portraits) during the campaign.
3. **Continental living-world momentum (`1204–1268`)** — `48` hardcoded multi-branch scripted world events (`144` branches total) driven by player-mutable `EventStore` world flags, anchoring three Ten-Directions Prodigy Assemblies (`1206`, `1226`, `1246`), five continental calamities/omens (`1213`, `1219`, `1231`, `1236`, `1242`), and two late-era Nascent Soul ascensions (`1258`, `1268`), reinforced by `18` pre-1200 era chronicles (`N-era-01..18`) and `36` deepened places covering all `20/20` continental regions.

### Before vs. After Metrics

| Domain / Artifact | Before (`HEAD`) | After (2026-12-05) | Delta |
|---|---:|---:|---:|
| `assets/data/world_history.json` — total people | `1,945` | **`1,977`** | `+32` (`16` Seeds + `16` Heroines) |
| `assets/data/world_history.json` — living cast (`R0/R1/R2/R3/R4`) | `1,784` (`922/642/181/37/2`) | **`1,816`** (`936/649/189/40/2`) | `+32` (`+14/+7/+8/+3/+0`) |
| `assets/data/world_history.json` — authored Tier-A/B `thien_phu` | `454` | **`486`** | `+32` |
| `assets/data/world_history.json` — pre-1200 chronicle events | `979` | **`997`** | `+18` (`N-era-01..18`) |
| `assets/data/cast_ratings.json` — precomputed Elo entries | `1,805` (`1,784` cast + `21` beasts) | **`1,837`** (`1,816` cast + `21` beasts) | `+32` (`0` clips, digest synced) |
| `assets/data/world_scripted_events.json` — scripted events / branches | `0` / `0` | **`48`** / **`144`** | `+48` events / `+144` branches |
| `assets/data/events_stories.json` — stories / story events | `92` / `128` | **`112`** / **`199`** | `+20` stories / `+71` events |
| `assets/data/events_hooks.json` — interactive hook templates | `395` | **`431`** | `+36` (`12` bonus + `12` world + `12` romance) |
| `assets/data/world_place_lore.json` — places deepened (all `20` regions) | `1,494` records | **`1,494`** (`36` deepened/authored) | `20/20` regions enriched |
| `design/world/cast_dao.json` — canonical cast Daos represented | `220` | **`231`** | `+11` canonical Daos |
| `assets/portraits/portraits.json` & `assets/portraits/cast/*.webp` | `1,966` (`0` phase variants) | **`2,034`** (`36` phase variants) | `+68` portraits (`0` orphans) |
| `assets/data/l10n/{en,vi}/world_scripted_events.json` | — | **`144` / `144`** | `1.0000 / 1.0000` parity |
| `assets/data/l10n/{en,vi}/` P0 / P1 data records | `100%` | **`11,210` P0 / `7,033` P1** | `1.0000 / 1.0000`, `0` violations |
| `assets/fonts/cjk/noto_serif_cjk_subset.otf` | subset | **`1,613` glyphs (`1.45 MB`)** | `G_tofu=0`, `bbox_clips=0` |
| `site/data/*.data.js` (Compendium bundle) | `29/29` | **`29/29` PASS** (`4,460` files, `749.11 MB`) | Synced (`characters/dao/history/places/planner`) |
| `tests/` GdUnit4 suite (`--all --jobs 10`) | `350` units / `2,752` cases | **`351` units / `2,754` cases** | `+1` engine unit (`64/64` buckets green) |
| `build/windows/TenThousandDaos.pck` | `2,216,705,819 B` | **`2,317,860,652 B`** (`2.16 GiB`) | `+101.15 MB` fresh release export |

---

## 2. Hydrogen vs. Neon A/B Benchmark Verdict

Before launching bulk creative authoring across 7 staging packs, a controlled head-to-head vertical-slice benchmark was run on the same prompt (1 Young Seed + 1 Heroine + 1 4-stage Story + 2 Scripted World Events + bilingual EN/VI L10n):

- **Hydrogen sample:** [`bench-hydrogen.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/overnight-content-2026-12-05/bench-hydrogen.json) (`70,794 B` — `ly_tuyet_ngan`, `diep_cam_loan`, `story_seed_ly_tuyet_ngan_frost_crack` [4 ev], `swe_ltn_1206_foundation_frost`, `swe_ltn_1222_vessel_heir`)
- **Neon sample:** [`bench-neon.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/overnight-content-2026-12-05/bench-neon.json) (`95,040 B` — `bach_ngung_lo`, `to_cam_loan`, `story_seed_bach_ngung_lo` [4 ev], `swe_bnl_1206_truc_co`, `swe_bnl_1222_ket_dan`)

| Rubric Criterion | Gemini 4 Hydrogen (`medium/high`) | Gemini 4 Neon (`high`) | Notes |
|---|---:|---:|---|
| Overall 100-Point Score | **`92 / 100`** | **`98 / 100`** | Both cleanly exceeded the `85+` ship bar |
| Wall-Clock Speed (per slice) | **`~5.0 min`** | **`~9.5 min`** | Hydrogen ran `~1.9×` faster per lane |
| Payload Richness | `70,794 B` | `95,040 B` | Neon produced tighter schema field completeness |
| Prose Quality, Hán-Việt Tone & Bilingual EN/VI | Strong, evocative, zero tone break | Reference-grade poetic precision & schema polish | Hydrogen's prose matched Neon's literary register when anchored to Neon's schema |
| Schema & Cross-Reference Strictness | Minor optional key variance until templated | Exact contract compliance (`cast_build`, `mutations`, `l10n`) | Neon's slice became the canonical schema template |

**Operational Decision:**
- **Adopted Neon's vertical slice** (`bach_ngung_lo`, `to_cam_loan`, and its exact JSON contract) as the **canonical schema template** and kept **Neon (`high`)** for **Lane E1 engine architecture/code**, **merge/verification scripts**, **visual portrait QC**, and **final QA verification**.
- **Dispatched Hydrogen** in parallel creative authoring lanes (`W1A`–`W2C`) pinned to Neon's schema template, cutting bulk creative wall-clock time nearly in half while maintaining `92+` prose quality and zero schema regressions at merge time (`tools/design/world/merge_overnight_2026_12_05.py`).

---

## 3. New Engine Systems Built (`Lane E1`)

All new engine code is unit-tested in [`scripted_world_events_and_life_portraits_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/scripted_world_events_and_life_portraits_test.gd) and live-verified over 70 years in [`probe_scripted_world_70y.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/probe_scripted_world_70y.gd):

### 3.1 Multi-Stage Life-Phase Portraits (`p0 → __p1 → __p2`)
- **Portrait Phase Resolver ([`portrait_picker.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/portraits/portrait_picker.gd)):**
  - Added `PortraitPicker.phase_for(f: Dictionary) -> int`:
    - **Phase `2` (`__p2`, Transcendent / Elder):** `realm >= 3` (Nascent Soul+) OR `(realm >= 2 and look == "elder")` OR `age >= 85`.
    - **Phase `1` (`__p1`, Prime / Core):** `realm >= 2` (Core Formation) OR `age >= 32` OR `(look != "youth" and realm >= 1)`.
    - **Phase `0` (Base `cast/<key>`):** Youth / default baseline.
  - Updated `PortraitPicker.key_for(f)` with graceful fallback: checks `cast/<key>__p2` when `ph >= 2`, then `cast/<key>__p1` when `ph >= 1`, then base `cast/<key>`. Characters without phase variants continue to resolve their base portrait with zero overhead.
- **Query Fields Wiring ([`game_query.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd)):**
  - Extended both `GameQuery.portrait_fields()` and `GameQuery.rankings()` portrait payloads with `"realm": ri` and `"age": int(age)` so Character Sheets, Tooltips, NPC Cards, and Power Rankings all reflect live visual aging and realm ascensions automatically.
- **Asset Pipeline ([`install_authored.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/asset-pipeline/portraits/install_authored.py)):**
  - Updated portrait installer and `--check` gate to recognize and validate `__p1` and `__p2` phase variants (`36` phase variants tracked cleanly alongside `1,998` base portraits = `2,034` total, `0` orphans).

### 3.2 `ScriptedWorldEvents` Engine
- **Core Module ([`scripted_world_events.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd)):**
  - Data source loaded via `GameData.world_scripted_events()` ([`game_data.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/game_data.gd)) with graceful `{}` fallback for isolated test fixtures.
  - Wired into `WorldTicker.tick()` ([`world_ticker.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_ticker.gd)) right after `EventEngine.run_npc_season()`, feeding emitted chronicle IDs directly into the seasonal `news` feed and `s8_events` (so Dao/build updates stay synchronized).
  - **Player-Agency Flag Interop:** Reads and writes persistent world flags via `EventStore` `"world"` scope (`has_world_flag`, `set_world_flag`, `clear_world_flag`) — the exact same flag store evaluated by `EventConditions` (`scope: "world"`), allowing player choices in stories/hooks to steer which of an event's 3 branches fires.
  - **Persistence & Idempotency:** Records every fired/skipped outcome (`branch_id`, `skipped_dead`, `skipped_no_branch`) in `WorldDB` (`world:w_scripted_events`) so save/load roundtrips never double-fire or lose state.
  - **Defensive Upgrade-Only Mutations:** Realm/stage promotions never regress an NPC who naturally broke through earlier; `awaken_dao` runs *before* `builds.on_breakthrough()` so authored Ways take precedence; `grant_gear` respects a `MAX_NPC_ITEMS = 64` safety cap; supports sect rank, home, techniques, traits/coping, flavor gear, ties, and world flags.
  - **Native-vs-GDScript Parity:** Deterministic index-based evaluation preserves exact parity across both `WorldCore` native ticks and GDScript ticks (`world_core_native_parity_test.gd` & `world_core_s2_parity_test.gd` green).

### 3.3 Final-Verification Engine Fix (`SessionMultiRunner`)
- During full-suite regression verification, the expanded hook pool caused a seasonal `blocking_event` to land on the exact `cap_seasons` boundary during `retreat_until_ripe` (`plant_plan_and_retreat_until_ripe_test.gd`).
- Fixed `_multi_continue_retreat_until_ripe()` in [`session_multi_runner.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd) so resuming after a boundary pause when `chunk_elapsed >= cap_seasons` emits the `cap_reached` pause cleanly in `0` extra seasons instead of overshooting `cap_seasons` by `1`.

---

## 4. All 16 Young Seeds (*Hạt Giống Thiên Kiêu*)

Contact sheets: [`portraits-seeds-1-8-contact.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/overnight-content-2026-12-05/portraits-seeds-1-8-contact.png) · [`portraits-seeds-9-16-contact.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/overnight-content-2026-12-05/portraits-seeds-9-16-contact.png)

All 16 seeds have full 3-phase portrait progressions (`p0` youth → `__p1` prime/Core → `__p2` elder/Nascent Soul, `48` portraits total) and live-verified realm & portrait phase transitions across 1200–1270.

| # | Key | Name | Sex | Born | Sect | Start Realm | Canonical Dao Way | Growth Arc (`1204 → 1268`) | Story / Hook ID | Portraits |
|---:|---|---|:-:|---:|---|---|---|---|---|---|
| 1 | `bach_ngung_lo` | Bạch Ngưng Lộ | F | 1184 | Băng Tâm Các (`bang_tam`) | Luyện Khí | `suong` (Sương Đạo) | Seals winter thermal fissure (`1206`) → Jade Vessel Array Core (`1222`) → Nascent Soul *Living Rime Covenant* (`1258`) | `story_seed_bach_ngung_lo` (4 ev) | `p0 / __p1 / __p2` |
| 2 | `tham_chieu_anh` | Thẩm Chiếu Ảnh | F | 1184 | Thiên Xu Tông (`thien_xu`) | Trúc Cơ | `nhat_thuc` (Nhật Thực Đạo) | Unlocks Bắc Thần Umbral counter-angle (`1207`) → Dual Light-Shade Core (`1223`) → Nascent Soul *Eclipse Arbiter* (`1268`) | `story_seed_tham_chieu_anh` (4 ev) | `p0 / __p1 / __p2` |
| 3 | `khuong_truc_kiem` | Khương Trực Kiếm | M | 1183 | Thiên Xu Tông (`thien_xu`) | Luyện Khí | `ky_luat` (Kỷ Luật Đạo) | Unbent Song Kiều bridge inquest (`1207`) → Mercy-balanced Metal-Earth Core (`1224`) → Law Enforcement High Warden | `ev_seed_khuong_truc_kiem` | `p0 / __p1 / __p2` |
| 4 | `do_thanh_tieu` | Đỗ Thanh Tiêu | F | 1185 | Tùng Đào Cung (`tung_dao`) | Luyện Khí | `dan` (Đan Đạo) | Calms rupturing furnace with bamboo flute (`1208`) → Pine-Dew Core (`1225`) → Grand Pill Mistress (`1236` Bloom) | `story_seed_do_thanh_tieu` (3 ev) | `p0 / __p1 / __p2` |
| 5 | `trieu_xich_ha` | Triệu Xích Hà | F | 1183 | Lạc Hà Tông (`lac_ha`) | Luyện Khí | `kiem` (Kiếm Đạo) | Unveils Seventh Dusk-Sword Stance (`1205`) → Sunset-Metal Core (`1221`) → Sword-Rain Stele Resonance (`1231`) | `story_seed_trieu_xich_ha` (4 ev) | `p0 / __p1 / __p2` |
| 6 | `han_truy_phong` | Hàn Truy Phong | M | 1182 | Lạc Hà Tông (`lac_ha`) | Luyện Khí | `thuong` (Thương Đạo) | Clears brother's debt & unites storm spearhead (`1205`) → Steppe-Wind Core (`1220`) → Frontier Spear Master | `ev_seed_han_truy_phong` | `p0 / __p1 / __p2` |
| 7 | `chuong_vu_cam` | Chương Vũ Cầm | F | 1184 | Thính Vũ Lâu (`thinh_vu`) | Luyện Khí | `cham_needle` (Châm Đạo) | Exposes forged envoy seal by rain-string resonance (`1208`) → Rain-Acoustic Core (`1224`) → Silent Rain Envoy | `story_seed_chuong_vu_cam` (3 ev) | `p0 / __p1 / __p2` |
| 8 | `sam_man_dang` | Sầm Mạn Đằng | F | 1185 | Thúy Vi Tông (`thuy_vi`) | Luyện Khí | `huyen_thu` (Huyền Thú Đạo) | Silver marten discovers emerald spirit-vine vein (`1209`) → Living-Forest Core (`1227`) → Verdant Beast Keeper | `story_seed_sam_man_dang` (4 ev) | `p0 / __p1 / __p2` |
| 9 | `lac_dong_minh` | Lạc Đồng Minh | M | 1183 | Phượng Minh Cung (`phuong_minh`) | Luyện Khí | `chuong_bell` (Chung Đạo) | Volcanic-bronze bell warns gate of vent flare (`1207`) → Phoenix-Bronze Core (`1223`) → Forge-Bell Master | `ev_seed_lac_dong_minh` | `p0 / __p1 / __p2` |
| 10 | `du_nguyet_giam` | Dư Nguyệt Giám | F | 1184 | Hàm Nguyệt Môn (`ham_nguyet`) | Luyện Khí | `kinh_guong` (Kính Đạo) | Shell-mirror charts predict winter lake inversion (`1208`) → Moon-Mirror Core (`1225`) → Lake Astrolabe Elder | `story_seed_du_nguyet_giam` (3 ev) | `p0 / __p1 / __p2`* |
| 11 | `vuong_kim_tri` | Vương Kim Tri | F | 1183 | Thiên Bảo Môn (`thien_bao`) | Luyện Khí | `tu_bao` (Tụ Bảo Đạo) | Exposes counterfeit mine deed on Vật Hoa stage (`1206`) → Golden-Ink Appraisal Core (`1221`) → `1246` Assembly Host | `story_seed_vuong_kim_tri` (4 ev) | `p0 / __p1 / __p2` |
| 12 | `diep_suong_ngai` | Diệp Sương Ngải | F | 1185 | Thải Chi Cốc (`thai_chi`) | Luyện Khí | `trung_swarm` (Trùng Đạo) | Frost-moth colony halts lingzhi damp-rot plague (`1210`) → Verdant-Dew Core (`1228`) → Symbiotic Swarm Elder | `story_seed_diep_suong_ngai` (3 ev) | `p0 / __p1 / __p2` |
| 13 | `phan_kinh_dao` | Phàn Kinh Đào | M | 1182 | Lãng Đào Môn (`lang_dao`) | Luyện Khí | `dao_arm` (Đao Đạo) | Cleaves hurricane squall at Nine Bends estuary (`1205`) → Storm-Tide Core (`1220`) → Naturally reached Hóa Thần in 70y probe | `ev_seed_phan_kinh_dao` | `p0 / __p1 / __p2`* |
| 14 | `cu_van_do` | Cù Vân Đồ | M | 1184 | Vân Khởi Quán (`van_khoi`) | Luyện Khí | `phuong_vi` (Phương Vị Đạo) | Cloud-vein chart guides novices out of rockslide (`1210`) → Cloud-Compass Core (`1229`) → Mountain Geomancer | `ev_seed_cu_van_do` | `p0 / __p1 / __p2` |
| 15 | `ninh_da_dang` | Ninh Dạ Đăng | F | 1184 | Unaligned (Tán Tu) | Luyện Khí | `tam_dang` (Tâm Đăng Đạo) | Shadow-folded lantern guides caravans through ambush (`1209`) → Umbral-Lantern Core (`1230`) → Legend of Eastern Ferries | `story_seed_ninh_da_dang` (4 ev) | `p0 / __p1 / __p2` |
| 16 | `dinh_pha_son` | Đinh Phá Sơn | M | 1181 | Unaligned (Tán Tu) | Trúc Cơ | `the` (Thể Đạo) | Braces collapsing granite gallery bare-handed (`1204`) → Mountain-Marrow Core (`1218`) → Unbound Ridge Titan | `ev_seed_dinh_pha_son` | `p0 / __p1 / __p2` |

\* `du_nguyet_giam__p2` and `phan_kinh_dao__p2` were QC-repainted for tighter chest-up framing and grand-elder age clarity.

---

## 5. All 16 Romance-Ready Beautiful Women Casts (*Hồng Nhan Đại Lục*)

Contact sheet: [`portraits-heroines-20-contact.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/overnight-content-2026-12-05/portraits-heroines-20-contact.png) (`16` base portraits + `4` Core Formation `__p1` ascensions = `20` portraits).

| # | Key | Name | Born | Start Realm | Sect | Canonical Dao Way | Romance / Rivalry Hook Summary | Story / Hook ID | Portraits |
|---:|---|---|---:|---|---|---|---|---|---|
| 1 | `to_cam_loan` | Tô Cẩm Loan | 1082 | Kết Đan | Phượng Minh Cung (`phuong_minh`) | `vu_dance` (Vũ Đạo) | Rejects court flattery; dares challengers to match three beats of her feather-fan Shao cadence before sharing the midnight Seventh Movement | `story_her_to_cam_loan` (4 ev) | `p0` |
| 2 | `ve_tinh_han` | Vệ Tinh Hàn | 860 | Nguyên Anh | Thiên Xu Tông (`thien_xu`) | `tinh` (Tinh Đạo) | Judges sword-intent like an unedited legal brief; respects only rivals who hold three clean exchanges without bending their principle | `story_her_ve_tinh_han` (4 ev) | `p0` |
| 3 | `tan_tuyet_cam` | Tần Tuyết Cầm | 1078 | Kết Đan | Băng Tâm Các (`bang_tam`) | `cam` (Cầm Đạo) | Glacier courtesy + a single razor-sharp zither chord exposing wasted footwork; warms only to someone who hears the hidden warmth beneath her snow strings | `story_her_tan_tuyet_cam` (4 ev) | `p0` |
| 4 | `hua_thanh_dao` | Hứa Thanh Đào | 835 | Nguyên Anh | Tùng Đào Cung (`tung_dao`) | `tao_hoa` (Tạo Hóa Đạo) | Refuses meek-alchemist stereotypes; tests contenders to pace her nine-turn elixir condensation and honor a three-hundred-year oath | `story_her_hua_thanh_dao` (3 ev) | `p0` |
| 5 | `tieu_lac_anh` | Tiêu Lạc Anh | 1092 | Kết Đan | Lạc Hà Tông (`lac_ha`) | `kiem` (Kiếm Đạo) | Cannot abide polite bows without steel behind them; draws her crimson-tasseled flying sword on sight of a worthy rival | `story_her_tieu_lac_anh` (4 ev) | `p0` |
| 6 | `tham_tich_vu` | Thẩm Tịch Vũ | 1086 | Kết Đan | Thính Vũ Lâu (`thinh_vu`) | `tan_parasol` (Tán Đạo) | Answers blunt intimidation with a silken murmur and a half-turn of her oiled-paper umbrella; trades guarded secrets in the rain | `story_her_tham_tich_vu` (3 ev) | `p0` |
| 7 | `lam_thuy_uyen` | Lâm Thúy Uyển | 1095 | Kết Đan | Thúy Vi Tông (`thuy_vi`) | `thu` (Thú Đạo) | Ignores sect pedigrees; judges every newcomer by how wild spirit beasts answer their breath and steadiness | `story_her_lam_thuy_uyen` (3 ev) | `p0` |
| 8 | `ngu_tich_nguyet` | Ngu Tịch Nguyệt | 1104 | Kết Đan | Hàm Nguyệt Môn (`ham_nguyet`) | `thai_am` (Thái Âm Đạo) | Appears half-lost stargazing until a foe steps onto a flawed array tile, reversing the bout with a flick of silver mirror light | `story_her_ngu_tich_nguyet` (3 ev) | `p0` |
| 9 | `kim_ngoc_khe` | Kim Ngọc Khê | 1162 | Trúc Cơ | Thiên Bảo Môn (`thien_bao`) | `giam_thach` (Giám Thạch Đạo) | Sparkling banter & golden abacus beads; exposes sham appraisal instincts before ascending to Core Formation (`1209`) | `story_her_kim_ngoc_khe` (4 ev) | **`p0 / __p1`** |
| 10 | `hua_thai_diep` | Hứa Thải Điệp | 1166 | Trúc Cơ | Thải Chi Cốc (`thai_chi`) | `y_med` (Y Đạo) | Sunlit healer gentleness backed by quiet iron when patients or herb terraces are threatened; awakens Way of Medicine at Core (`1212`) | `ev_her_hua_thai_diep` | **`p0 / __p1`** |
| 11 | `ha_trieu_dao` | Hạ Triều Dao | 1108 | Kết Đan | Lãng Đào Môn (`lang_dao`) | `thuong` (Thương Đạo) | Laughs into breaking waves; dares mainland cultivators to keep footing on a pitching skiff deck during a coastal squall | `ev_her_ha_trieu_dao` | `p0` |
| 12 | `lieu_binh_lan` | Liễu Bình Lan | 1164 | Trúc Cơ | Bình Thủy Môn (`binh_thuy`) | `bich_thuy` (Bích Thủy Đạo) | Silences dock bullies from a drifting lotus-pad without raising her voice; forms Jade-Mirror Core (`1214`) | `ev_her_lieu_binh_lan` | **`p0 / __p1`** |
| 13 | `mac_van_thu` | Mạc Vân Thư | 1102 | Kết Đan | Vân Khởi Quán (`van_khoi`) | `mac_ink` (Mặc Đạo) | Rejects stiff scholar airs; folds painted paper cranes that take flight from inn fans, daring strangers to catch them | `ev_her_mac_van_thu` | `p0` |
| 14 | `lang_hong_tieu` | Lăng Hồng Tiêu | 890 | Nguyên Anh | Unaligned (Tán Tu) | `tieu_ngao` (Tiếu Ngạo Đạo) | Mocks puffed-up sect heirs by tossing her plum-wine gourd and drawing three crimson afterimages before it lands (`1224` Duel) | `story_her_lang_hong_tieu` (3 ev) | `p0`* |
| 15 | `yen_thinh_dang` | Yến Thính Đăng | 1165 | Trúc Cơ | Unaligned (Tán Tu) | `chiem_omen` (Chiêm Bốc Đạo) | Refuses spirit-stone prices; trades twilight hexagram readings only for a genuine personal truth; turns the hexagram at Core (`1216`) | `ev_her_yen_thinh_dang` | **`p0 / __p1`** |
| 16 | `ly_hong_sa` | Lý Hồng Sa | 1161 | Trúc Cơ | Unaligned (Tán Tu) | `thu` (Thú Đạo) | Zero patience for desert complaints; tosses a leather water-skin and dares soft mainlanders to outride her across the dunes | `ev_her_ly_hong_sa` | `p0` |

\* `lang_hong_tieu` was QC-repainted (`1` repaint in `x-overnight_heroines`) to sharpen pose clarity and crimson-gourd composition.

---

## 6. 48 Hardcoded Scripted Living-World Events (`144` Branches, Years `1204–1268`)

Stored in [`world_scripted_events.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/world_scripted_events.json) with full EN/VI L10n (`144` records each). Every event defines `3` conditional branches (`player-allied`, `rival/disrupted`, and `default/baseline`) evaluated deterministically via `EventStore` `"world"` flags.

### 6.1 Continental Mega-Arcs & Climax Events (`10` Events · `30` Branches)
1. **Ten-Directions Prodigy Assemblies (*Thập Phương Tân Tú Đại Hội*, 3 Decennial Tournaments):**
   - `Y1206 S0` — `swe_arc_1206_tan_tu_1` (`tham_chieu_anh`): *First Rising Stars Assembly: Eclipse and Crimson Dusk Shine*
   - `Y1226 S0` — `swe_arc_1226_tan_tu_2` (`khuong_truc_kiem`): *Second Rising Stars Assembly: Prime Core Formation Clash*
   - `Y1246 S0` — `swe_arc_1246_tan_tu_3` (`vuong_kim_tri`): *Third Rising Stars Assembly: Passing the Torch*
2. **Northern Glacier Cold-Tide:**
   - `Y1213 S2` — `swe_arc_1213_glacier_tide` (`bach_ngung_lo`): *Northern Glacier Cold-Tide: Living Rime and Moon Mirrors Steady the Ice Veins*
3. **Phoenix-Ash Ruin Opening:**
   - `Y1219 S1` — `swe_arc_1219_phoenix_ash_ruin` (`to_cam_loan`): *Phoenix-Ash Ruin Opens to Shao Cadence at Chúc Dung Vent*
4. **Western Sword-Rain Stele Resonance:**
   - `Y1231 S2` — `swe_arc_1231_sword_rain_stele` (`trieu_xich_ha`): *Western Sword-Rain Stele Resonance: Lạc Hà and Thính Vũ Harmonize*
5. **Eastern Ancient Herb-Vein Bloom:**
   - `Y1236 S0` — `swe_arc_1236_herb_vein_bloom` (`do_thanh_tieu`): *Eastern Spirit-Vein Bloom: Ancient Herb Valleys Reawaken Together*
6. **Mid-Century Solar Eclipse & Nascent Soul Climaxes:**
   - `Y1242 S3` — `swe_arc_1242_solar_eclipse` (`tu_nhat_minh`): *Night of the Solar Eclipse: Bắc Thần Hall Holds Balance Across the Realm*
   - `Y1258 S3` — `swe_arc_1258_nguyen_anh_north` (`bach_ngung_lo`): *Bạch Ngưng Lộ Ascends to Nascent Soul: The Living Rime Covenant*
   - `Y1268 S0` — `swe_arc_1268_nguyen_anh_pivot` (`tham_chieu_anh`): *Thẩm Chiếu Ảnh Ascends to Nascent Soul: Grand Convergence of the Pivot*

### 6.2 Young Seed Personal Milestones (`32` Events · `96` Branches)
- **Early Breakthrough / Defining Trial Wave (`16` events, `Y1204–Y1210`):**
  - `Y1204 S3` `swe_dps_1204_quarry_stand` (Đinh Phá Sơn) · `Y1205 S1` `swe_pkd_1205_truc_co` (Phàn Kinh Đào) · `Y1205 S2` `swe_txh_1205_truc_co` (Triệu Xích Hà) · `Y1205 S3` `swe_htp_1205_truc_co` (Hàn Truy Phong) · `Y1206 S2` `swe_vkt_1206_truc_co` (Vương Kim Tri) · `Y1206 S3` `swe_bnl_1206_truc_co` (Bạch Ngưng Lộ) · `Y1207 S1` `swe_ktk_1207_truc_co` (Khương Trực Kiếm) · `Y1207 S1` `swe_ldm_1207_truc_co` (Lạc Đồng Minh) · `Y1207 S2` `swe_tca_1207_eclipse_array` (Thẩm Chiếu Ảnh) · `Y1208 S0` `swe_dtt_1208_truc_co` (Đỗ Thanh Tiêu) · `Y1208 S2` `swe_cvc_1208_truc_co` (Chương Vũ Cầm) · `Y1208 S3` `swe_dng_1208_truc_co` (Dư Nguyệt Giám) · `Y1209 S0` `swe_smd_1209_truc_co` (Sầm Mạn Đằng) · `Y1209 S3` `swe_ndd_1209_truc_co` (Ninh Dạ Đăng) · `Y1210 S0` `swe_dsn_1210_truc_co` (Diệp Sương Ngải) · `Y1210 S2` `swe_cvd_1210_truc_co` (Cù Vân Đồ).
- **Prime Core Formation (*Kết Đan*) Wave (`16` events, `Y1218–Y1230` — triggers `__p1` portrait phase & Dao awakenings):**
  - `Y1218 S2` `swe_dps_1218_ket_dan` · `Y1220 S1` `swe_pkd_1220_ket_dan` · `Y1220 S2` `swe_htp_1220_ket_dan` · `Y1221 S0` `swe_vkt_1221_ket_dan` · `Y1221 S2` `swe_txh_1221_ket_dan` · `Y1222 S0` `swe_bnl_1222_ket_dan` · `Y1223 S0` `swe_tca_1223_ket_dan` · `Y1223 S1` `swe_ldm_1223_ket_dan` · `Y1224 S0` `swe_cvc_1224_ket_dan` · `Y1224 S2` `swe_ktk_1224_ket_dan` · `Y1225 S0` `swe_dtt_1225_ket_dan` · `Y1225 S2` `swe_dng_1225_ket_dan` · `Y1227 S1` `swe_smd_1227_ket_dan` · `Y1228 S0` `swe_dsn_1228_ket_dan` · `Y1229 S0` `swe_cvd_1229_ket_dan` · `Y1230 S2` `swe_ndd_1230_ket_dan`.

### 6.3 Heroine Turning Points (`6` Events · `18` Branches)
- **4 Core Formation Ascensions (activating `__p1` portraits):**
  - `Y1209 S2` `swe_knk_1209_ket_dan` (`kim_ngoc_khe`) — *Kim Ngọc Khê Condenses Her Golden Core at Thiên Bảo Hall*
  - `Y1212 S0` `swe_htd_1212_ket_dan` (`hua_thai_diep`) — *Hứa Thải Điệp Awakens the Way of Medicine at Core Formation*
  - `Y1214 S1` `swe_lbl_1214_ket_dan` (`lieu_binh_lan`) — *Liễu Bình Lan Condenses Her Golden Core: Jade Mirror Above Calm Waters*
  - `Y1216 S3` `swe_ytd_1216_ket_dan` (`yen_thinh_dang`) — *Yến Thính Đăng Turns the Hexagram at Core Formation*
- **2 Signature Legend Moments:**
  - `Y1215 S2` `swe_tcl_1215_seventh_movement` (`to_cam_loan`) — *Tô Cẩm Loan Unveils the Seventh Shao Movement at Phượng Minh Palace*
  - `Y1224 S2` `swe_lht_1224_crimson_duel` (`lang_hong_tieu`) — *Crimson Cloud Duel Ends an Ancient Border Feud*

---

## 7. 20 Stories (`71` Events), 36 Hooks, 36 Deepened Places & 18 Pre-1200 Chronicles

### 7.1 20 Multi-Stage Stories (`71` Authored Events)
- **10 Young Seed Stories (`36` events — [`pack_stories_seeds.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/overnight_2026_12_05/pack_stories_seeds.json)):**
  - `story_seed_bach_ngung_lo` (4 ev, *Sương Trên Khe Ấm*), `story_seed_tham_chieu_anh` (4 ev, *Nhật Thực Nơi Đài Bắc Thần*), `story_seed_do_thanh_tieu` (3 ev, *Khúc Tiêu Giải Độc Rừng Tùng*), `story_seed_trieu_xich_ha` (4 ev, *Kiếm Ráng Chiều Bên Cầu Núi*), `story_seed_chuong_vu_cam` (3 ev, *Tiếng Bước Chân Trong Hiên Mưa*), `story_seed_sam_man_dang` (4 ev, *Bầy Thú Nhỏ Giữa Rừng Thúy Vi*), `story_seed_du_nguyet_giam` (3 ev, *Bóng Trăng Lệch Trên Hạo Nguyệt Hồ*), `story_seed_vuong_kim_tri` (4 ev, *Kim Mặc Phù Nơi Sàn Đấu Giá*), `story_seed_diep_suong_ngai` (3 ev, *Mật Đêm Trên Ruộng Linh Chi*), `story_seed_ninh_da_dang` (4 ev, *Ánh Đèn Bến Đò Mù Sương*).
- **10 Heroine Stories (`35` events — [`pack_stories_heroines.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/overnight_2026_12_05/pack_stories_heroines.json)):**
  - `story_her_to_cam_loan` (4 ev, *Khúc Thiều Đêm Tro*), `story_her_ve_tinh_han` (4 ev, *Kiếm Bút Bắc Thần*), `story_her_tan_tuyet_cam` (4 ev, *Huyền Ấm Đêm Tuyết*), `story_her_hua_thanh_dao` (3 ev, *Ước Thệ Ba Trăm Năm*), `story_her_tieu_lac_anh` (4 ev, *Kiếm Ý Hoàng Hôn*), `story_her_tham_tich_vu` (3 ev, *Màn Mưa Che Mật Tín*), `story_her_lam_thuy_uyen` (3 ev, *Thú Ngữ Bích Lâm*), `story_her_ngu_tich_nguyet` (3 ev, *Kính Nguyệt Định Tinh*), `story_her_kim_ngoc_khe` (4 ev, *Bàn Tính Vàng & Di Vật Thất Lạc*), `story_her_lang_hong_tieu` (3 ev, *Rượu Mận Hồng Tiêu*).

### 7.2 36 Interactive & Romance Hooks (`events_hooks.json`: `395 → 431`)
- **6 Bonus Seed Hooks:** `ev_seed_khuong_truc_kiem`, `ev_seed_han_truy_phong`, `ev_seed_lac_dong_minh`, `ev_seed_phan_kinh_dao`, `ev_seed_cu_van_do`, `ev_seed_dinh_pha_son`.
- **6 Bonus Heroine Hooks:** `ev_her_ha_trieu_dao`, `ev_her_hua_thai_diep`, `ev_her_lieu_binh_lan`, `ev_her_mac_van_thu`, `ev_her_yen_thinh_dang`, `ev_her_ly_hong_sa`.
- **12 Living-World Regional/Seasonal Hooks (`ev_ov_w01..w12`):** Spring lantern talisman stall, frost-fissure crystal spray, Phoenix bell chant on volcanic ash stairs, rain-soaked sword-stele meditation, mist-valley herb rivalry, tidal-wharf sea-beast pearl auction, desert mirage stele, young-disciple sparring ground, mid-year solar eclipse omen, roving river tea-boat Dao debate, unfinished ancient formation bridge, and breakthrough wine-toast celebration.
- **12 Romance & Dao-Companion Hooks (`ev_ov_r01..r12`):** Midnight rooftop tea, spontaneous three-exchange spar, sudden spirit-rain shelter, mending a chipped jade hairpin, defending against slander, festival token exchange, late-night lantern stroll, flute-and-zither Dao duet, tending meridian backlash after breakthrough, playful appraisal banter, back-to-back ambush defense, and peach-blossom vow.

### 7.3 36 Deepened Places Across All `20/20` Continental Regions
Authored in [`pack_world_places_chronicles.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/overnight_2026_12_05/pack_world_places_chronicles.json) across `6` macro-regions covering every one of the `20` continental regions (`29` newly authored entries + `7` deepened existing landmarks, `100%` bilingual EN/VI in `world_place_lore.json`):
- **Cô Vụ Đảo:** Tương Phùng Thị (`49`), Nhàn Vân Quán (`364`) · **Cô Yên Mạc:** Phí Sa Thang (`1401`), Lãnh Hương Các (`1412`) · **Cửu Khúc Xuyên:** Hoành Độ Thôn (`1229`), Đoạn Vân Viện (`1259`) · **Dao Quang Lĩnh:** Họa Tinh Đường (`1328`), Thanh Đằng Mạch (`1334`) · **Hàn Sương Châu:** Lãnh Giang Phái (`361`), Đoạn Băng Nhai (`1427`) · **Kinh Trập Sơn:** Hạnh Hoa Thị (`54`), Lôi Trúc Lâm (`440`) · **Lãnh Nguyệt Lâm:** Sương Tùng Các (`948`), Nguyệt Tân Trấn (`934`) · **Ngư Ca Xuyên:** Hạc Đinh Thị (`51`), U Lan Cốc (`547`) · **Ngọc Hành Sơn:** Chân Kim Các (`427`), Thiết Môn Bảo (`654`) · **Ngọc Hồ Sơn:** Băng Trụ Phong (`1362`), Hàn Diễm Khẩu (`252`) · **Thanh Loan Lĩnh:** Hộ Lâm Đường (`1105`), Tuyến Thiên Hạp (`1148`), Tĩnh Tuyết Tự (`1154`) · **Thiên Tuyền Nguyên:** Thiên Quyền Thị (`52`), Địa Hỏa Mạch (`561`) · **Thu Thủy Loan:** Hoa Ổ Viện (`312`) · **Thâm Tùng Hải:** Tuần Tùng Đường (`376`), Thúy Ba Mạch (`1209`) · **Thê Ngô Lĩnh:** Thiều Âm Thị (`53`) · **Tiêu Vũ Lâm:** Vũ Linh Đường (`372`) · **Triêu Dương Nguyên:** Vọng Triều Đường (`337`) · **Trường Thiên Nguyên:** Nhạn Trận Môn (`367`) · **Tuyết Hỏa Giác:** Vụ Ẩn Môn (`1063`), Lưu Hỏa Khẩu (`1080`), Bích Tân Trấn (`1036`) · **Đan Huyệt Châu:** Chúc Dung Khẩu (`253`).

### 7.4 18 Pre-1200 Historical Chronicles (`N-era-01..18`, Years `792–1190`)
Foreshadowing every major post-1200 arc, sect oath, and landmark (`world_history.json`: `979 → 997`, `0` bare Hán-Việt violations):
- `N-era-01` (`Y792`, oath) Vân Khởi cliff pact · `N-era-02` (`Y818`, discovery) spring-runoff herb & estuary survey · `N-era-03` (`Y842`, seal_laid) Hàn Diễm Khẩu midwinter blue-flame seal · `N-era-04` (`Y878`, discovery) southern badlands patrol post-Phá Quân · `N-era-05` (`Y912`, omen) Ngư Ca Xuyên karst-orchid quake · `N-era-06` (`Y936`, discovery) Kích Khánh Đường foundation chamber · `N-era-07` (`Y960`, pact) founding of the Ten Directions Prodigy Assembly (*Thập Phương Tân Tú Đại Hội*) · `N-era-08` (`Y980`, festival) third Prodigy Assembly at Vật Hoa Market · `N-era-09` (`Y998`, omen) Nguyệt Tân Trấn winter-solstice lantern shift · `N-era-10` (`Y1015`, oath) Nine-Bend flood-orphan sanctuary · `N-era-11` (`Y1048`, omen) Kinh Lôi violet-lightning omen · `N-era-12` (`Y1070`, oath) Lãnh Hương Các plum-grove pact · `N-era-13` (`Y1100`, festival) `1100` Prodigy Assembly at Tùng Đào · `N-era-14` (`Y1124`, discovery) Tuyến Thiên Hạp meltwater discovery · `N-era-15` (`Y1145`, natural) Chúc Dung Khẩu 49-day ash dormancy · `N-era-16` (`Y1164`, oath) Tương Phùng Thị sea-fog raft pact · `N-era-17` (`Y1182`, omen) Băng Trụ Phong three blue-ice fractures chiming like struck bronze · `N-era-18` (`Y1190`, festival) `1190` Prodigy Assembly beside Chân Kim Các.

---

## 8. Portrait Generation Cost & Visual QC Summary

All portraits were generated on **`gpt-image-2`**, **`low`** quality (`1024×1536`), following the project's low-quality default and visual QC repaint policy.

| Batch | Log Path | Unique Keys | Initial Calls | Repaints | Total Calls | Input Tokens (Text / Image) | Output Image Tokens | Est. Cost (USD) |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `x-overnight_heroines` | [`cost_log.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/asset-pipeline/portraits/out/authored/x-overnight_heroines/cost_log.json) | `20` (`16` base + `4` `__p1`) | `20` | `1` (`lang_hong_tieu`) | `21` | `22,497` / `6,144` | `3,318` | `$0.2678` |
| `x-overnight_seeds_1` | [`cost_log.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/asset-pipeline/portraits/out/authored/x-overnight_seeds_1/cost_log.json) | `24` (`8` seeds × 3 phases) | `24` | `0` | `24` | `27,476` / `24,576` | `3,792` | `$0.4553` |
| `x-overnight_seeds_2` | [`cost_log.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/asset-pipeline/portraits/out/authored/x-overnight_seeds_2/cost_log.json) | `24` (`8` seeds × 3 phases) | `24` | `2` (`du_nguyet_giam__p2`, `phan_kinh_dao__p2`) | `26` | `26,542` (total in) | `4,108` | `$0.2970` |
| **Total** | — | **`68` portraits** | **`68`** | **`3` repaints** | **`71` calls** | **`107,235` in** | **`11,218` out** | **`$1.0201` (`~$1.02`)** |

- **Installation & Parity Gate (`install_authored.py --check`):** `authored portraits 2034; installed now 2034 (phase variants 36); cast webp with no authored portrait: none` (`0` orphans, `0` missing `.import` sidecars).
- **Visual QC Contact Sheets:**
  - [`portraits-seeds-1-8-contact.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/overnight-content-2026-12-05/portraits-seeds-1-8-contact.png)
  - [`portraits-seeds-9-16-contact.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/overnight-content-2026-12-05/portraits-seeds-9-16-contact.png)
  - [`portraits-heroines-20-contact.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/overnight-content-2026-12-05/portraits-heroines-20-contact.png)

---

## 9. Full Verification Gates & Playable Build Receipt

All verification commands were executed serially with zero overlapping Godot processes.

### 9.1 Full GdUnit4 Regression Suite (`--all --jobs 10` + Targeted Re-Runs)
- **Full Suite Run (`python -I tools/run-tests-balanced.py --all --jobs 10`):**
  - Scope: **`351` units / `2,754` cases** across **`64` buckets**, wall **`354.1 s`** (serial sum `3,270.5 s`, **`9.24×`** speedup), `0` errors, `0` orphans.
  - Initial run: `60/64` buckets passed immediately (including new `scripted_world_events_and_life_portraits_test.gd` in `B57` and all timing tests — `ui_l10n_ime_refresh_test.gd` & `refining_success_fuel_knapsack_test.gd` passed cleanly even under `--jobs 10`).
  - **4 buckets updated & verified 100% green:**
    1. `B25` — [`dao_do_mastery_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/dao_do/dao_do_mastery_test.gd): synced hardcoded `cast_ratings.json` count `1,805 → 1,837` (`6/6` PASS, `18.8 s`).
    2. `B35` — [`cast_builds_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/cast_builds_test.gd): synced hardcoded living cast `1,784 → 1,816` and authored Tier-A/B `thien_phu` `454 → 486` (`PASS`).
    3. `B40` — [`quest_balance_probe_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/quests/quest_balance_probe_test.gd): decoupled AC-QS-139 binomial(1000, 0.02) RNG salt from `world_history.json` cast-count shifts by using fixed `PROBE_ACTOR_ID := "p_ac_qs_139"` (`PASS`; combined with `cast_builds_test.gd`: `8/8` cases in `17.1 s`).
    4. `B10` — [`plant_plan_and_retreat_until_ripe_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/session/plant_plan_and_retreat_until_ripe_test.gd) & [`session_multi_runner.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd): handled seasonal `blocking_event` pauses in `test_ac3_bottleneck_retreat_with_cap12_cap7_warmup_and_zero_auto_harvest` (matching the sibling AC-3 tests) and fixed the `_multi_continue_retreat_until_ripe` edge case where a `blocking_event` on the exact `cap_seasons` boundary failed to emit `cap_reached` (`8/8` cases PASS isolated in `22.0 s`).
  - **Final Verdict:** **`351/351` units · `2,754/2,754` cases · `64/64` buckets · `0` errors · `0` failures · `0` orphans.**

### 9.2 70-Year Live Scripted-World Probe (`probe_scripted_world_70y.gd`)
- Seed `101`, `1200 → 1270` (`30.8 s`, `exit 0`):
  - **Scripted Events:** `total=48 | due=48 | fired_branch=48 | skipped_dead=0 | skipped_no_branch=0 | missed_due=0`.
  - **Young Seeds (`16/16`):** `advanced_realm=16 | saw __p1=16 | saw __p2=16` (all `16` alive at age `85–89`, transitioning smoothly through `p0 → __p1 → __p2`; `bach_ngung_lo` `R0→R3`, `tham_chieu_anh` `R1→R3`, `phan_kinh_dao` `R0→R4`, remaining 13 `R0/R1→R2`).
  - **Macro Invariants:** `|gap|_max = 4.606e-7`, `d_scale in_band=true`, `living=5,000`, `great_sects_active=7`, `collapsed=[]` → **`PROBE VERDICT: PASS`**.

### 9.3 2-Seed 60-Year Macro Economy & Living-World Balance (`world_sim.gd`)

| Metric (`--years 60 --ratings off`) | Seed `101` (`1200 → 1260`) | Seed `202` (`1200 → 1260`) | Status |
|---|---:|---:|---|
| `d_scale_in_band` (`[0.50, 2.00]`) | **`true`** (`0.6119..1.8668`) | **`true`** (`0.6119..1.8672`) | **PASS** |
| `d_scale` (`beast / herb / ore / special`) | `0.6119 / 1.7553 / 1.8347 / 1.8668` | `0.6119 / 1.7381 / 1.8373 / 1.8672` | **PASS** |
| `|gap|_max` (MoneyLedger conservation) | **`4.606e-7`** (`240/240` zero-gap) | **`3.788e-7`** (`240/240` zero-gap) | **PASS** |
| `ac_re_37_violations` | **`0`** | **`0`** | **PASS** |
| `hoard_violations` (`max_ratio` / `70` windows) | **`0`** (`0.857`) | **`0`** (`0.761`) | **PASS** |
| Collapsing great sects | **`0 / 7`** (`7/7` thriving) | **`0 / 7`** (`7/7` thriving) | **PASS** |
| `s1` (*Thiên Xu Tông*) health at `Y1260` | **`thriving`**, `11` holdings, `8` vassals, treasury `128,404.0`, `0` wars | **`thriving`**, `11` holdings, `8` vassals, treasury `113,433.8`, `0` wars | **PASS** |
| Living cultivators (`end / min`) | `4,999 / 4,999` | `5,000 / 4,999` | **PASS** |

### 9.4 L10n CI (with Godot `font_check`), Compendium & Headless UI Crawler
- **Full L10n CI (`python -I tools/l10n/run_l10n_ci.py`):** **`PASS` (`exit 0`)** — `C_ui(vi/en)=1.0000/1.0000 (3,940 keys)` | `C_data_P0(vi/en)=1.0000/1.0000 (11,210 recs)` | `C_data_P1(vi/en)=1.0000/1.0000 (7,033 recs)` | `K_collision=0` | `world_history_bare_hv=0/997` | `data_bin_l10n_bytes=0` | `preset1_ok=True` | `G_tofu=0` | `H_ratio=[1.4375, 1.5000]` | `bbox_clips=0` | `violations=0`.
- **Compendium Verification (`python -I tools/site/verify_site.py`):** **`29/29 PASS` (`0` failures)** — `28` site files (`23.19 MB`) + `4,432` media files (`725.92 MB`) = `4,460` files (`749.11 MB`); Node VM `EntityTooltip` `11/11` types resolved (`0` undefined/NaN).
- **Headless UI Crawler (`tools/qa/crawl_ui.gd` → [`ui-crawl-2026-12-05.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/overnight-content-2026-12-05/ui-crawl-2026-12-05.json)):** **`PASS` (`exit 0`)** — **`632` screens visited**, **`runtime_findings=0`**, **`orphan_delta=0`**, **`raw_l10n_key=0`** (`36` text findings are strictly expected synthetic `placeholder_art` tooltips in `Window:rankings:populated`; `9` layout findings are expected empty-bar/empty-log `zero_size` controls before fill).

### 9.5 Fresh Playable Windows Release Export & Boot Receipt
- **Export Command:** `Godot_v4.7.1-stable_win64_console.exe --headless --path . --export-release "Windows Desktop" build/windows/TenThousandDaos.exe` → **`exit 0`** in **`59.42 s`**.
- **Exported Artifacts (`build/windows/`):**

| File | Exact Size (Bytes) | Timestamp (Local) |
|---|---:|---|
| `TenThousandDaos.exe` | `109,212,160` | `2026-12-05 01:20:20` |
| `TenThousandDaos.console.exe` | `188,928` | `2026-12-05 01:20:20` |
| `TenThousandDaos.pck` | `2,317,860,652` | `2026-12-05 01:21:05` |
| `fight_core.windows.template_release.x86_64.dll` | `2,016,256` | `2026-12-05 01:21:06` |
| `world_core.windows.template_release.x86_64.dll` | `834,560` | `2026-12-05 01:21:06` |

- **Boot Checks:**
  - `build/windows/TenThousandDaos.exe --headless --quit-after 5` → **`exit 0`**, `0` script/PCK/GDExtension errors.
  - `build/windows/TenThousandDaos.console.exe --headless --quit-after 5` → **`exit 0`**, `0` script/PCK/GDExtension errors (only expected `DirAccess` notices for unpopulated optional `res://assets/audio/*` subdirectories owned by the separate audio thread).
