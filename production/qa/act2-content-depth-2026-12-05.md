# Act II Content Depth Pass — Final Verification & Completion Report (2026-12-05)

**Campaign Title:** *Hundred Sects Contending & Beauties of the Dao* (*Bách Tông Tranh Minh & Hồng Nhan Đạo Lữ*)  
**Date:** 2026-12-05  
**Companion Report (Act I):** [overnight-content-depth-2026-12-05.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/overnight-content-depth-2026-12-05.md) (committed at `b1402a322`)  
**Scope:** Phase-2 romance & Dao Companion (*Đạo Lữ*) sequels, grown-up Young Seed sequels, 18 existing young standouts elevated with image-conditioned `__p1`/`__p2` portraits & 2-stage scripted arcs, 43 middle-sect continental expansion (`16` new casts, `24` crises spanning `1208–1345`, `100` deepened places across all `20/20` regions, `24` hooks, `12` pre-1200 chronicles), portrait generation & visual QC, L10n/compendium sync, full serial verification, and fresh Windows release export.  
**Working Tree Status:** Verified 100% green, uncommitted (ready for review & selective commit; `design/audio/` and `prototypes/audio/` strictly untouched).

---

## 1. Executive Summary & Cumulative Growth (Before Act I → After Act I → After Act II)

### Mission & Architectural Progression
Building directly on Act I's `ScriptedWorldEvents` and Multi-Stage Life-Phase Portrait (`p0 → __p1 → __p2`) foundations (`b1402a322`), **Act II** transforms the continent of *Ten Thousand Daos* (*Vạn Đạo Trường Sinh*) into a full **150-year living-world campaign (`1200–1350`)** across three major pillars:
1. **Pillar A — Deepened Relationships & `dao_lu` Payoffs (`22` Sequel Stories, `74` Authored Events):** Every Act I heroine and grown-up Young Seed receives a multi-stage Phase-2 culmination leading to Dao Companion (*Đạo Lữ*) vows or lifelong rival/confidant pacts, crowned by `2` cross-heroine clashes (*Phoenix Flame Meets Sunset Edge* and *North Star Against the Rain-Screen*).
2. **Pillar B — Elevating the Original Generation (`18` Existing Young Standouts, `36` Image-Conditioned Portraits, `36` Scripted Arcs, `18` Hooks):** Eighteen existing young Qi Condensation disciples across the continent are upgraded to full 3-phase visual progression (`p0 → __p1 → __p2`) with Core Formation (`1212–1226`) and Nascent Soul (`1267–1285`) scripted arcs, bringing the total live-aging cast to **`34` characters (`16` Act I Seeds + `18` Existing Standouts)**.
3. **Pillar C — 43 Middle Sects & 150-Year Continental Horizon (`16` New Middle-Sect Casts, `24` Crises `1208–1345`, `100` Deepened Places, `24` Hooks, `12` Chronicles):** Middle sects across every continental macro-region gain charismatic signature figures (`16` newly painted casts with `48` new relationship ties), `24` player-steerable continental crises stretching to Year `1345`, `100` deepened places (`5` in every single one of the `20/20` regions), `24` regional hooks, and `12` pre-1200 middle-sect chronicles (`N-mid-01..12`).

### Combined Act I + Act II Cumulative Growth Table

| Domain / Artifact | Before Act I (`HEAD~1`) | After Act I (`b1402a322`) | After Act II (2026-12-05) | Act II Delta | Combined Delta |
|---|---:|---:|---:|---:|---:|
| `assets/data/world_history.json` — total people | `1,945` | `1,977` | **`1,993`** | `+16` | `+48` |
| `assets/data/world_history.json` — living cast (`R0/R1/R2/R3/R4`) | `1,784` (`922/642/181/37/2`) | `1,816` (`936/649/189/40/2`) | **`1,832`** (`936/656/198/40/2`) | `+16` (`+0/+7/+9/+0/+0`) | `+48` (`+14/+14/+17/+3/+0`) |
| `assets/data/world_history.json` — authored Tier-A/B `thien_phu` | `454` | `486` | **`502`** | `+16` | `+48` |
| `assets/data/world_history.json` — pre-1200 chronicles | `979` | `997` | **`1,009`** | `+12` (`N-mid-01..12`) | `+30` |
| `assets/data/world_history.json` — authored relationship `ties` | `2,072` | `2,168` | **`2,216`** | `+48` | `+144` |
| `assets/data/cast_ratings.json` — precomputed Elo entries | `1,805` (`1,784` + `21` beasts) | `1,837` (`1,816` + `21` beasts) | **`1,853`** (`1,832` + `21` beasts) | `+16` (`0` clips) | `+48` |
| `design/world/cast_dao.json` — canonical cast Dao entries | `220` | `231` | **`240`** (`171` held / `69` scripted, `92` Ways) | `+9` | `+20` |
| `assets/data/world_scripted_events.json` — events / branches | `0` / `0` | `48` / `144` (`1204–1268`) | **`108`** / **`324`** (`1204–1345`) | `+60` / `+180` | `+108` / `+324` |
| `assets/data/events_stories.json` — stories / story events | `92` / `128` | `112` / `199` | **`134`** / **`273`** | `+22` / `+74` | `+42` / `+145` |
| `assets/data/events_hooks.json` — interactive hook templates | `395` | `431` | **`473`** | `+42` (`18` existing + `24` middle-sect) | `+78` |
| `assets/data/world_place_lore.json` — places deepened (`20/20` regions) | `0` (in campaign) | `36` deepened (`1,494` total) | **`136` deepened** (`1,494` total) | `+100` (`5` per region × `20`) | `+136` |
| `assets/portraits/portraits.json` & `assets/portraits/cast/*.webp` | `1,966` (`0` phase) | `2,034` (`36` phase) | **`2,086`** (**`72` phase variants**) | `+52` (`+36` phase, `+16` base) | `+120` (`+72` phase) |
| Growing cast with full 3-phase `p0 → __p1 → __p2` | `0` | `16` Seeds (+ `4` `__p1` Heroines) | **`34`** (`16` Seeds + `18` Existing; + `4` `__p1`) | `+18` | `+34` |
| `assets/data/l10n/{en,vi}/world_scripted_events.json` | — | `144` / `144` | **`324`** / **`324`** | `+180` / `+180` | `+324` / `+324` |
| `assets/data/l10n/{en,vi}/` P0 / P1 data records | `100%` | `11,210` P0 / `7,033` P1 | **`11,348` P0 / `7,061` P1** | `+138` P0 / `+28` P1 | `1.0000 / 1.0000`, `0` violations |
| `assets/fonts/cjk/noto_serif_cjk_subset.otf` | subset | `1,613` glyphs (`1.45 MB`) | **`1,613` glyphs (`1,448,132 B`)** | `0` missing (`G_tofu=0`) | `bbox_clips=0` |
| `site/data/*.data.js` (Compendium bundle) | `29/29` | `29/29` (`4,460` files, `749.11 MB`) | **`29/29` PASS** (`4,476` files, `752.86 MB`) | `+16` media, `+3.75 MB` | `5,050` search entries |
| `tests/` GdUnit4 suite (`--all --jobs 10`) | `350` units / `2,752` cases | `351` units / `2,754` cases | **`351` units / `2,758` cases** | `+4` cases (`64/64` buckets green) | `+1` unit / `+6` cases |
| `build/windows/TenThousandDaos.pck` | `2,216,705,819 B` | `2,317,860,652 B` | **`2,394,357,660 B`** (`2.23 GiB`) | `+76.50 MB` | `+177.65 MB` |
| Portrait API Spend (`gpt-image-2`, `low`, token formula) | `$0.00` | `$1.0201` (`68` portraits, `3` repaints) | **`$2.1317` (`~$2.13`)** | **`$1.1116` (`~$1.11`, `52` portraits, `7` repaints)** | **`120` portraits (`10` repaints, `130` calls)** |

---

## 2. Pillar A — 22 Phase-2 Romance, `dao_lu` Courtship & Grown-Up Young Seed Sequel Stories (`74` Events)

### 2.1 `A2-1`: 12 Heroine & Cross-Heroine Phase-2 Stories (`40` Events)
Source staging pack: [`pack_act2_romance_sequels.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act2_2026_12_05/pack_act2_romance_sequels.json) (`10` heroine Dao Companion courtship sequels + `2` cross-heroine clashes).

| # | Story ID | Heroine(s) | Ev | English Title | Vietnamese Title | `dao_lu` / Branching Finale Progression |
|---:|---|---|---:|---|---|---|
| 1 | `story_her2_to_cam_loan` | Tô Cẩm Loan (`to_cam_loan`) | `4` | *Dance of Two Flames* | *Vũ Khúc Song Hành* | `dao_lu` + Rival split: Ash Terrace Tremor & Seventh Movement → Tang Kế Ti's Ledger Audit → Vow on a Shared Breath (`3a`) / Eternal Rivals Above the Volcanic Ridge (`3b`) |
| 2 | `story_her2_ve_tinh_han` | Vệ Tinh Hàn (`ve_tinh_han`) | `3` | *Vow Beneath the North Star* | *Tinh Đấu Ước Thề* | `dao_lu`: Tribunal Before Bắc Thần Điện → Night Watch Under the Armillary Dome → Vow Beneath the North Star |
| 3 | `story_her2_tan_tuyet_cam` | Tần Tuyết Cầm (`tan_tuyet_cam`) | `4` | *Duet on the Frozen String* | *Băng Cầm Hòa Điệu* | `dao_lu` + Confidant split: Solstice Blizzard & Hidden Flask → Unsealing the Warm Strings → Seven Warm Strings (`3a`) / Sworn Confidants in the Snow Pavilion (`3b`) |
| 4 | `story_her2_hua_thanh_dao` | Hứa Thanh Đào (`hua_thanh_dao`) | `3` | *Blossoms Beyond Three Centuries* | *Đào Hoa Bất Lão* | `dao_lu`: Final Kiln-Firing of the Three-Century Oath → Laying Ancient Grief Beside the Root → Peach-Blossom Tea for Springs to Come |
| 5 | `story_her2_tieu_lac_anh` | Tiêu Lạc Anh (`tieu_lac_anh`) | `3` | *Crossing Blades at Dusk* | *Tà Dương Vấn Kiếm* | `dao_lu`: Crimson Cliff and Unsparing Steel → Holding Her Guarded Left Shoulder → Scarlet Sash Tied to Sunset Steel |
| 6 | `story_her2_tham_tich_vu` | Thẩm Tịch Vũ (`tham_tich_vu`) | `3` | *Beneath One Rain-Parasol* | *Dưới Tán Ô Mưa* | `dao_lu`: Purge Order in the Night Rain → Sheltering Kin Along the Storm Road → One Umbrella Through the Storm |
| 7 | `story_her2_lam_thuy_uyen` | Lâm Thúy Uyển (`lam_thuy_uyen`) | `3` | *Witness of the Spirit Grove* | *Linh Thú Chứng Tâm* | `dao_lu`: The Spirit Crane's Choice → Defying the Pill-Collar Enforcers → Silver Bell Beneath Emerald Boughs |
| 8 | `story_her2_ngu_tich_nguyet` | Ngu Tịch Nguyệt (`ngu_tich_nguyet`) | `3` | *Twin Reflections in the Moon Mirror* | *Nguyệt Kính Song Ảnh* | `dao_lu`: Observatory Roof Before the Eclipse → Anchoring the Eclipse Tides → Your Star Beside Hers |
| 9 | `story_her2_kim_ngoc_khe` | Kim Ngọc Khê (`kim_ngoc_khe`) | `3` | *What the Golden Abacus Cannot Weigh* | *Bàn Tính Không Đong Lòng* | `dao_lu`: Core Formation Abacus Seal → Bloodless Coup at the Velvet Counter → The Debt Beyond the Golden Abacus |
| 10 | `story_her2_lang_hong_tieu` | Lăng Hồng Tiêu (`lang_hong_tieu`) | `3` | *One Cup of Plum Wine in Crimson Clouds* | *Một Chén Mận Giữa Mây Hồng* | `dao_lu`: Ambush at the Mountain Outpost → Back-to-Back in Crimson Petals → Last Cup of Plum Wine on the Ridge |
| 11 | `story_her2_cross_flame_sunset` | Tô Cẩm Loan & Tiêu Lạc Anh | `4` | *When Phoenix Flame Meets Sunset Edge* | *Phượng Hỏa Gặp Tà Dương* | Cross-Heroine split: Phoenix Fan Meets Sunset Steel → Crossfire on the Mountain Road → Sunset Toast of Flame & Cloud (`3a`) / Unyielding Sparks of Twin Pride (`3b`) |
| 12 | `story_her2_cross_star_rain` | Vệ Tinh Hàn & Thẩm Tịch Vũ | `4` | *North Star Against the Rain-Screen* | *Bắc Thần Đối Màn Mưa* | Cross-Heroine split: Sealed Scroll Between Starlight & Rain → Candlelight Parley at Third Watch → Starlight Candor Through the Rain (`3a`) / Silent Pact of Canopy & Star (`3b`) |

### 2.2 `A2-2`: 10 Grown-Up Young Seed Sequel Stories (`34` Events)
Source staging pack: [`pack_act2_seed_sequels.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act2_2026_12_05/pack_act2_seed_sequels.json) — all `10` stories follow the matured Core Formation / Nascent Soul Young Seeds (`__p1`/`__p2` era) and unlock `dao_lu` vows or sworn-rival closures.

| # | Story ID | Young Seed | Ev | English Title | Vietnamese Title | Progression & Branching Outcome |
|---:|---|---|---:|---|---|---|
| 1 | `story_seed2_bach_ngung_lo` | Bạch Ngưng Lộ (`bach_ngung_lo`) | `4` | *The Cracked Celadon Cup Returns* | *Chén Sứ Năm Xưa Trên Ngọc Hồ* | `dao_lu` + Rival split: Warm Pine Tea Without Waiting for Frost → Five Rime-Mirrors Over the Warm Vein → A Warm Cup Beneath Falling Snow (`3a`) / Living Rime Measures Unyielding Frost (`3b`) |
| 2 | `story_seed2_tham_chieu_anh` | Thẩm Chiếu Ảnh (`tham_chieu_anh`) | `4` | *Eclipse Beneath the Nine Stars* | *Nhật Thực Dưới Cửu Tinh* | `dao_lu` + Rival split: Eclipse Beneath the Nine Stars → The Twin-Shadow Ridge → An Unbroken Corona (`3a`) / Twin Mirrors Measure the Eclipse (`3b`) |
| 3 | `story_seed2_do_thanh_tieu` | Đỗ Thanh Tiêu (`do_thanh_tieu`) | `3` | *Pine-Scent Flute at the Elixir Kiln* | *Khúc Tiêu Tùng Hương* | `dao_lu`: Pine-Scent Flute at the Elixir Kiln → Turbulence in the Fourth-Tier Furnace → Three Dew-Pills Beneath the Pines |
| 4 | `story_seed2_trieu_xich_ha` | Triệu Xích Hà (`trieu_xich_ha`) | `4` | *Seven Blades of the Evening Cloud* | *Thất Kiếm Xích Hà* | `dao_lu` + Rival split: Seven Blades of the Evening Cloud → The Old Smelter Beneath Cloud Bridge → Blades Standing Shoulder-to-Shoulder at Dusk (`3a`) / Rematch on the Western Cliff (`3b`) |
| 5 | `story_seed2_chuong_vu_cam` | Chương Vũ Cầm (`chuong_vu_cam`) | `3` | *Rain That Tells No Lies* | *Mưa Đêm Không Dối Trá* | `dao_lu`: Rain That Tells No Lies → Seven Water-Needles Over the Zither → Beneath the Eaves Without a Mask |
| 6 | `story_seed2_sam_man_dang` | Sầm Mạn Đằng (`sam_man_dang`) | `3` | *The White Marten of the Deep Canopy* | *Bạch Điêu Giữa Đại Lâm* | `dao_lu`: The White Marten of the Deep Canopy → Guarding the Ancient Spirit-Tree Heart → Beneath a Canopy Without Cages |
| 7 | `story_seed2_du_nguyet_giam` | Dư Nguyệt Giám (`du_nguyet_giam`) | `3` | *Three Mirrors Under the Harvest Moon* | *Tam Kính Soi Trăng* | `dao_lu`: Three Mirrors Under the Harvest Moon → The Anchor Within the Star-Array → An Unshaken Moon on Still Water |
| 8 | `story_seed2_vuong_kim_tri` | Vương Kim Tri (`vuong_kim_tri`) | `3` | *The Worth of an Unpriced Promise* | *Giá Trị Của Một Lời Hẹn* | `dao_lu`: The Worth of an Unpriced Promise → Gilded Scales Against Counterfeit Seals → The Treasure Beyond Appraisal |
| 9 | `story_seed2_diep_suong_ngai` | Diệp Sương Ngải (`diep_suong_ngai`) | `3` | *Frost-Moths Over the Night Blossom* | *Sương Nga Nở Hoa Đêm* | `dao_lu`: Frost-Moths Over the Night Blossom → Dawn Vigil at the Mist Kiln → Dew of Quiet Dawn |
| 10 | `story_seed2_ninh_da_dang` | Ninh Dạ Đăng (`ninh_da_dang`) | `4` | *The Ferry Lantern That Never Dims* | *Bến Đèn Đêm Không Lạc* | `dao_lu` + Rival split: The Ferry Lantern That Never Dims → Lanterns Across Three Darkened Provinces → One Lantern Kept Beside the Hearth (`3a`) / Lantern-Light Tested on the Stone Bridge (`3b`) |

---

## 3. Pillar B — 18 Existing Young Standouts Elevated (`36` Image-Conditioned Portraits, `36` Scripted Arcs, `18` Hooks)

Source staging pack: [`pack_act2_existing_cast_arcs.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act2_2026_12_05/pack_act2_existing_cast_arcs.json)  
Visual QC Contact Sheets:
- Characters 1–9 (`18` phase portraits): [`portraits-existing-1-9-contact.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act2-content-2026-12-05/portraits-existing-1-9-contact.png)
- Characters 10–18 (`18` phase portraits): [`portraits-existing-10-18-contact.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act2-content-2026-12-05/portraits-existing-10-18-contact.png)

All 18 existing young cultivators (`born 1172–1184`, starting at *Luyện Khí*) received **image-conditioned** `__p1` (Prime / Core Formation) and `__p2` (Elder / Nascent Soul) portraits anchored directly to their original `p0` portrait, `2` multi-branch `ScriptedWorldEvents` milestones (`36` events / `108` branches total), and `1` bespoke interactive hook (`ev_ex_*`). Every one of the `18/18` characters transitioned `R0 → R3` and displayed all 3 portrait phases (`p0 → __p1 → __p2`) in the live 150-year probe.

| # | Key | Name | Sex | Born | Sect | Awakened Dao Way(s) | Core Formation Arc (`__p1`) | Nascent Soul Arc (`__p2`) | Hook ID | Portraits |
|---:|---|---|:-:|---:|---|---|---|---|---|---|
| 1 | `ho_tieu_dam` | Hồ Tiểu Đàm | F | 1178 | Băng Tâm Các (`bang_tam`) | `nhuoc_thuy` / `suong` | `Y1219 S3` `swe_ex_ho_tieu_dam_1219_ket_dan` | `Y1274 S0` `swe_ex_ho_tieu_dam_1274_nguyen_anh` | `ev_ex_ho_tieu_dam` | `p0 / __p1 / __p2` |
| 2 | `sa_kinh_nhi` | Sa Kình Nhi | F | 1182 | Bình Thủy Môn (`binh_thuy`) | `trieu` / `cuong_phong` | `Y1222 S1` `swe_ex_sa_kinh_nhi_1222_ket_dan` | `Y1277 S1` `swe_ex_sa_kinh_nhi_1277_nguyen_anh` | `ev_ex_sa_kinh_nhi` | `p0 / __p1 / __p2` |
| 3 | `to_mo_van` | Tô Mộ Vân | F | 1176 | Lạc Hà Tông (`lac_ha`) | `mac_ink` / `an` | `Y1214 S2` `swe_ex_to_mo_van_1214_ket_dan` | `Y1270 S2` `swe_ex_to_mo_van_1270_nguyen_anh` | `ev_ex_to_mo_van` | `p0 / __p1 / __p2` |
| 4 | `do_tieu_lien` | Đồ Tiểu Liên | F | 1182 | Lạc Hà Tông (`lac_ha`) | `tin` / `kiem` | `Y1223 S2` `swe_ex_do_tieu_lien_1223_ket_dan` | `Y1281 S2` `swe_ex_do_tieu_lien_1281_nguyen_anh` | `ev_ex_do_tieu_lien` | `p0 / __p1 / __p2` |
| 5 | `ta_quy_yen` | Tạ Quy Yến | M | 1180 | Lạc Hà Tông (`lac_ha`) | `an` / `mac_ink` | `Y1220 S0` `swe_ex_ta_quy_yen_1220_ket_dan` | `Y1276 S0` `swe_ex_ta_quy_yen_1276_nguyen_anh` | `ev_ex_ta_quy_yen` | `p0 / __p1 / __p2` |
| 6 | `ly_khe_thu` | Lý Khê Thư | F | 1184 | Nam Phố Đường (`nam_pho`) | `hoa_lac` | `Y1225 S0` `swe_ex_ly_khe_thu_1225_ket_dan` | `Y1283 S0` `swe_ex_ly_khe_thu_1283_nguyen_anh` | `ev_ex_ly_khe_thu` | `p0 / __p1* / __p2*` |
| 7 | `kha_thanh_mieu` | Kha Thanh Miêu | F | 1182 | Phượng Minh Cung (`phuong_minh`) | `than_moc` / `moc` | `Y1224 S1` `swe_ex_kha_thanh_mieu_1224_ket_dan` | `Y1282 S1` `swe_ex_kha_thanh_mieu_1282_nguyen_anh` | `ev_ex_kha_thanh_mieu` | `p0 / __p1* / __p2*` |
| 8 | `du_chuc_nhi` | Dư Chúc Nhi | F | 1180 | Unaligned (Tán Tu) | `hoa` / `quyen` | `Y1220 S3` `swe_ex_du_chuc_nhi_1220_ket_dan` | `Y1275 S3` `swe_ex_du_chuc_nhi_1275_nguyen_anh` | `ev_ex_du_chuc_nhi` | `p0 / __p1 / __p2` |
| 9 | `banh_tieu_dien` | Bành Tiểu Điện | F | 1183 | Unaligned (Tán Tu) | `loi` | `Y1223 S1` `swe_ex_banh_tieu_dien_1223_ket_dan` | `Y1279 S1` `swe_ex_banh_tieu_dien_1279_nguyen_anh` | `ev_ex_banh_tieu_dien` | `p0 / __p1 / __p2` |
| 10 | `nguy_minh_giam` | Ngụy Minh Giám | F | 1182 | Thiên Bảo Trai (`thien_bao`) | `giam_thach` | `Y1222 S2` `swe_ex_nguy_minh_giam_1222_ket_dan` | `Y1280 S2` `swe_ex_nguy_minh_giam_1280_nguyen_anh` | `ev_ex_nguy_minh_giam` | `p0 / __p1 / __p2` |
| 11 | `doan_thuong_hi` | Doãn Thường Hi | F | 1172 | Thiên Xu Tông (`thien_xu`) | `can_bang` / `kim` | `Y1212 S0` `swe_ex_doan_thuong_hi_1212_ket_dan` | `Y1267 S3` `swe_ex_doan_thuong_hi_1267_nguyen_anh` | `ev_ex_doan_thuong_hi` | `p0 / __p1 / __p2` |
| 12 | `mac_kinh_trap` | Mặc Kinh Trập | F | 1174 | Thiên Xu Tông (`thien_xu`) | `loi` / `kiem` | `Y1214 S1` `swe_ex_mac_kinh_trap_1214_ket_dan` | `Y1268 S1` `swe_ex_mac_kinh_trap_1268_nguyen_anh` | `ev_ex_mac_kinh_trap` | `p0 / __p1 / __p2` |
| 13 | `nhieu_ha_loi` | Nhiêu Hạ Lôi | F | 1182 | Thính Vũ Lâu (`thinh_vu`) | `van_kiep` / `loi` | `Y1221 S1` `swe_ex_nhieu_ha_loi_1221_ket_dan` | `Y1276 S1` `swe_ex_nhieu_ha_loi_1276_nguyen_anh` | `ev_ex_nhieu_ha_loi` | `p0 / __p1 / __p2` |
| 14 | `chau_tieu_dam` | Châu Tiểu Đàm | M | 1180 | Thính Vũ Lâu (`thinh_vu`) | `vu` / `thuy` | `Y1222 S0` `swe_ex_chau_tieu_dam_1222_ket_dan` | `Y1278 S0` `swe_ex_chau_tieu_dam_1278_nguyen_anh` | `ev_ex_chau_tieu_dam` | `p0 / __p1 / __p2` |
| 15 | `nghiem_to_to` | Nghiêm Tố Tố | F | 1176 | Thính Vũ Lâu (`thinh_vu`) | `tam_dang` / `kim` | `Y1218 S2` `swe_ex_nghiem_to_to_1218_ket_dan` | `Y1274 S2` `swe_ex_nghiem_to_to_1274_nguyen_anh` | `ev_ex_nghiem_to_to` | `p0 / __p1 / __p2` |
| 16 | `me_dien_nhi` | Mễ Điền Nhi | F | 1180 | Thúy Vi Tông (`thuy_vi`) | `nong` / `tho` | `Y1221 S2` `swe_ex_me_dien_nhi_1221_ket_dan` | `Y1277 S2` `swe_ex_me_dien_nhi_1277_nguyen_anh` | `ev_ex_me_dien_nhi` | `p0 / __p1 / __p2` |
| 17 | `phu_lien_kieu` | Phù Liên Kiều | M | 1176 | Thúy Vi Tông (`thuy_vi`) | `chan_gia` | `Y1217 S0` `swe_ex_phu_lien_kieu_1217_ket_dan` | `Y1273 S0` `swe_ex_phu_lien_kieu_1273_nguyen_anh` | `ev_ex_phu_lien_kieu` | `p0 / __p1 / __p2` |
| 18 | `trinh_van_thanh` | Trình Văn Thanh | M | 1183 | Tùng Đào Cung (`tung_dao`) | `thanh_am` | `Y1226 S2` `swe_ex_trinh_van_thanh_1226_ket_dan` | `Y1285 S2` `swe_ex_trinh_van_thanh_1285_nguyen_anh` | `ev_ex_trinh_van_thanh` | `p0 / __p1 / __p2` |

\* `ly_khe_thu__p1`, `ly_khe_thu__p2`, `kha_thanh_mieu__p1`, and `kha_thanh_mieu__p2` were QC-repainted (`4` repaints in `x-act2_existing_1`) to sharpen likeness continuity, age progression, and framing consistency with their base portraits.

---

## 4. Pillar C — 43 Middle Sects & 150-Year Continental Expansion (`16` Casts, `24` Crises, `100` Places, `24` Hooks, `12` Chronicles)

Source staging packs: [`pack_act2_middle_sects_and_crises.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act2_2026_12_05/pack_act2_middle_sects_and_crises.json) · [`pack_act2_places_hooks_chronicles.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act2_2026_12_05/pack_act2_places_hooks_chronicles.json)  
Visual QC Contact Sheet: [`portraits-middle-sects-16-contact.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act2-content-2026-12-05/portraits-middle-sects-16-contact.png) (`16` new base portraits).

### 4.1 16 New Middle-Sect Casts (`12` Female / `4` Male, `9` Kết Đan / `7` Trúc Cơ, `48` Ties)

| # | Key | Name (Hán-Việt) | Sex | Born | Start Realm | Middle Sect | Rank | Canonical Dao Way (Facet) | Character Role & Signature |
|---:|---|---|:-:|---:|---|---|---|---|---|
| 1 | `van_thanh_le` | Văn Thanh Lê (文清梨) | F | 1094 | Kết Đan | Lê Hoa Am (`le_hoa`) | Chân Truyền | `kiem` (*Hàn Phong*) | Frost-edged sword-nun guarding the northern glacier shrine approaches |
| 2 | `tong_hong_tu` | Tống Hồng Tụ (宋紅袖) | F | 1098 | Kết Đan | Hồng Đậu Trang (`hong_dau`) | Chân Truyền | `ti` (*Sợi Duyên*) | Velvet-voiced Mistress of the Second Trellis negotiating night-market herb tolls |
| 3 | `ky_ngao_mai`* | Kỷ Ngạo Mai (紀傲梅) | F | 1164 | Trúc Cơ | Ngạo Tuyết Phái (`ngao_tuyet`) | Nội Môn | `ngao` (*Bất Khuất*) | Lead Inner-Gate metal-sword prodigy testing challengers on the Plum Stair |
| 4 | `tong_thuy_vu` | Tống Thúy Vũ (宋翠羽) | F | 1090 | Kết Đan | Bách Vũ Các (`bach_vu`) | Trưởng Lão | `xa` (*Ưng Nhãn*) | Canopy patrol elder & spirit-archer guarding southern air-routes |
| 5 | `ha_pho_lan` | Hạ Phố Lan (夏浦蘭) | F | 1163 | Trúc Cơ | Nam Phố Đường (`nam_pho`) | Chấp Sự | `nhan_tinh` (*Hương Khói*) | River-dock herbalist & ferry talisman steward brewing mist-bane salves |
| 6 | `luc_truy_van` | Lục Truy Vân (陸追雲) | F | 1096 | Kết Đan | Mục Vân Trang (`muc_van`) | Chân Truyền | `phong` (*Phiêu*) | Lead outrider & spirit-steed tamer commanding western steppe remount runs |
| 7 | `so_cuu_tieu` | Sở Cửu Tiêu (楚九簫) | F | 1092 | Kết Đan | Cửu Cao Phái (`cuu_cao`) | Trưởng Lão | `cam` (*Tiêu*) | Silver-tongued envoy-elder whose wind-flute calls mist-cranes across Nine Marshes |
| 8 | `dam_da_hoa` | Đàm Dạ Hỏa (譚夜火) | F | 1162 | Trúc Cơ | Dạ Quang Môn (`da_quang`) | Nội Môn | `am` (*Thích Khách*) | Dry-witted desert blade hunting oath-breakers along the Đà Linh edge |
| 9 | `chu_xich_thiet` | Chử Xích Thiết (褚赤鐵) | M | 1065 | Kết Đan | Hồng Lô Cốc (`hong_lo`) | Trưởng Lão | `ren` (*Lò Hỏa*) | Eccentric master weapon-smith quenching volcano-iron in coastal snow-brine |
| 10 | `ta_truc_quan` | Tạ Trúc Quân (謝竹君) | F | 1161 | Trúc Cơ | Trúc Thực Viên (`truc_thuc`) | Nội Môn | `tra` (*Nhất Thủy*) | Calm garden scholar brewing 60-year bamboo-dew tea that steadies heart demons |
| 11 | `vu_thanh_tuyen`* | Vũ Thanh Tuyền (武清泉) | F | 1095 | Kết Đan | Lễ Tuyền Phái (`le_tuyen`) | Trưởng Lão | `y_med` (*Hồi Xuân*) | Graceful ritual-dancer & healer whose silver water-bells mend fractured meridians |
| 12 | `mac_tam_phong`* | Mạc Tam Phong (莫三鋒) | M | 1088 | Kết Đan | Tầm Kiếm Đường (`tam_kiem`) | Khách Khanh | `kiem` (*Kiếm Ý*) | Taciturn sentinel carrying three notch-filed swords above the eastern ice-stair pass |
| 13 | `lam_chieu_loan` | Lâm Chiếu Loan (林照鸞) | F | 1163 | Trúc Cơ | Minh Loan Các (`minh_loan`) | Nội Môn | `kinh_guong` (*Kính Diện*) | Patient bronze-and-mirror artisan grinding acoustic mirrors beside Cloud Bridge bells |
| 14 | `hua_van_quang` | Hứa Vãn Quang (許晚光) | F | 1165 | Trúc Cơ | Yên Quang Các (`yen_quang`) | Nội Môn | `vu` (*Màn Sương*) | Gentle twilight herb-gatherer hunting dusk-blooming antidote roots by spirit-lantern |
| 15 | `luong_suong_tung` | Lương Sương Tùng (梁霜松) | M | 1085 | Kết Đan | Sương Tùng Các (`suong_tung`) | Khách Khanh | `thu_keep` (*Canh Cổng*) | Weathered northern lake-warden guarding birch-resin paper roads and ward lanterns |
| 16 | `tong_mac_tinh` | Tống Mặc Tinh (宋墨星) | M | 1158 | Trúc Cơ | Họa Tinh Đường (`hoa_tinh`) | Nội Môn | `hoa_paint` (*Bút Pháp*) | Quiet astronomical brush-master mapping Dipper leyline shifts in pine soot |

\* `ky_ngao_mai`, `mac_tam_phong`, and `vu_thanh_tuyen` were QC-repainted (`3` repaints in `x-act2_middle_sects`) for crisp face clarity, weapon/bell silhouette accuracy, and tonal cohesion.

### 4.2 24 Continental & Middle-Sect Crises (`72` Branches, Years `1208–1345`)

| # | Year / Season | Event ID | Lead Character | Middle Sect | 3 Branches | Baseline Headline (EN / VI) |
|---:|---|---|---|---|---|---|
| 1 | `Y1208 S2` | `swe_cr_1208_da_quang_desert_toll` | Đàm Dạ Hỏa | Dạ Quang Môn (`da_quang`) | `truce / raid / default` | Midnight Standoff Outside Đà Linh Town (*Đêm Vây Đoàn Xe Ngoài Đà Linh Trấn*) |
| 2 | `Y1211 S1` | `swe_cr_1211_chan_kim_thoi_tinh_ore` | Tưởng Bách Luyện | Chân Kim Các (`chan_kim`) | `joint_assay / seize / default` | Sealing the Overpressured Vein at Thiên Ngoại Mine (*Phong Hầm Tránh Sập Mạch Thiên Ngoại*) |
| 3 | `Y1214 S3` | `swe_cr_1214_le_hoa_tam_kiem_pass` | Văn Thanh Lê | Lê Hoa Am (`le_hoa`) | `pact / duel / default` | Snowbound Vigil Along the Lê Hoa Pass (*Đêm Tuyết Lấp Cửa Đèo Lê Hoa*) |
| 4 | `Y1217 S2` | `swe_cr_1217_hong_dau_caravan_night` | Tống Hồng Tụ | Hồng Đậu Trang (`hong_dau`) | `mercy / raid / default` | Warning Bells Through the Yên Kiều Night Mist (*Tiếng Chuông Cảnh Báo Đêm Yên Kiều*) |
| 5 | `Y1220 S0` | `swe_cr_1220_hoa_cai_cinnabar_vein` | La Tử Vi | Hoa Cái Đường (`hoa_cai`) | `stabilize / exploit / default` | Emergency Venting of the Hoa Cái Cinnabar Furnaces (*Di Tản Hầm Lò Chu Sa Hoa Cái*) |
| 6 | `Y1223 S3` | `swe_cr_1223_lanh_giang_trac_anh_ice` | Bồ Tọa Tuyết | Lãnh Giang Phái (`lanh_giang`) | `pact / toll / default` | Early Pack-Ice Locks the Hàn Giang Estuary (*Mùa Băng Sớm Khóa Cửa Hàn Giang*) |
| 7 | `Y1226 S1` | `swe_cr_1226_tuan_tung_van_hac_woods` | Hứa Vãn Cung | Tuần Tùng Đường (`tuan_tung`) | `pact / logging / default` | Joint Beast Drive Along the Pine Ravines (*Tuần Rừng Xua Thú Giữa Vạn Hác Và Tuần Tùng*) |
| 8 | `Y1229 S1` | `swe_cr_1229_coc_vu_xuyen_lam_rain` | Dương Hảo Vũ | Cốc Vũ Quán (`coc_vu`) | `rain_pact / hoard / default` | Three-Night Rain Rite Over the Parched Cốc Vũ Terraces (*Đàn Cầu Mưa Kéo Dài Trên Ruộng Cốc Vũ*) |
| 9 | `Y1233 S3` | `swe_cr_1233_thu_phan_grave_raid` | Lý Hận Bích | Thu Phần Các (`thu_phan`) | `containment / raid / default` | Cold Mist Along the Thu Phần Grave Border (*Đêm Sương Lạnh Quanh Rừng Mộ Thu Phần*) |
| 10 | `Y1237 S2` | `swe_cr_1237_ngao_tuyet_phat_y_duel` | Kỷ Ngạo Mai | Ngạo Tuyết Phái (`ngao_tuyet`) | `upset_clean / fierce_clash / default` | Ngạo Tuyết Claims Top Honors at Phất Y Valley (*Hội Kiếm Phất Y Vinh Danh Ngạo Tuyết*) |
| 11 | `Y1241 S1` | `swe_cr_1241_chuc_ha_phan_vu_silk_fire` | Nhiễm Thanh Lam | Chức Hà Các (`chuc_ha`) | `divert / tribute / default` | Banking the Magma Fissure Below Chức Hà (*Khóa Khe Hỏa Mạch Dưới Đồi Chức Hà*) |
| 12 | `Y1244 S2` | `swe_cr_1244_nam_pho_yen_quang_ferry` | Hạ Phố Lan | Nam Phố Đường (`nam_pho`) | `cure / quarantine / default` | Night Lanterns Over the Miasma-Bound Ferry Landing (*Thắp Đèn Giải Chướng Trên Bến Nam Phố*) |
| 13 | `Y1248 S3` | `swe_cr_1248_minh_loan_vong_trieu_bells` | Lâm Chiếu Loan | Minh Loan Các (`minh_loan`) | `harmonize / salvage / default` | Re-Lighting the Sunken Tide Beacon Off Bell Wharf (*Thắp Lại Đèn Tháp Cổ Ngoài Bến Chuông*) |
| 14 | `Y1252 S0` | `swe_cr_1252_ho_lam_vu_an_mist` | Đằng Bích Lưu | Hộ Lâm Đường (`ho_lam`) | `alliance / burn / default` | Containment Mist Around Phù Kiều Town (*Khóa Rừng Sương Ngoài Phù Kiều Trấn*) |
| 15 | `Y1257 S2` | `swe_cr_1257_nhan_van_nhan_tran_marsh` | Mễ Phù Vân | Nhàn Vân Quán (`nhan_van`) | `upset / iron_win / default` | Ink Clouds and Iron Geese Draw Even on the Lake Plain (*Bất Phân Thắng Bại Trên Đầm Nhàn Vân*) |
| 16 | `Y1263 S1` | `swe_cr_1263_bach_vu_truc_thuc_canopy` | Tạ Trúc Quân | Trúc Thực Viên (`truc_thuc`) | `sanctuary / monopoly / default` | Sixty-Year Bamboo Bloom Across the Southern Woods (*Mùa Hoa Trúc Sáu Mươi Năm Nơi Rừng Nam*) |
| 17 | `Y1271 S3` | `swe_cr_1271_hong_lo_suong_tung_north` | Chử Xích Thiết | Hồng Lô Cốc (`hong_lo`) | `convoy / ration / default` | Crossing the Ice Shelf to Keep the North Furnaces Lit (*Vượt Băng Giữ Nhịp Lò Lửa Phương Bắc*) |
| 18 | `Y1276 S1` | `swe_cr_1276_cuu_cao_muc_van_steppe` | Sở Cửu Tiêu | Cửu Cao Phái (`cuu_cao`) | `relay / race / default` | Guiding Courier Lines Around the Steppe Migration (*Hộ Tống Bầy Thú Di Cư Qua Thảo Nguyên Tây*) |
| 19 | `Y1280 S2` | `swe_cr_1280_continental_vein_shift` | Tống Mặc Tinh | Họa Tinh Đường (`hoa_tinh`) | `recalibrate / hoard_chart / default` | The 1280 Leyline Tremor Across the Northern Plateau (*Đại Biến Địa Mạch Năm 1280 Trên Cao Nguyên Bắc*) |
| 20 | `Y1288 S0` | `swe_cr_1288_le_tuyen_spring_blight` | Vũ Thanh Tuyền | Lễ Tuyền Phái (`le_tuyen`) | `purify / barter / default` | Filtering the Tainted Channels at Cam Lộ Spring (*Lọc Độc Mạch Suối Cam Lộ Nơi Lễ Tuyền*) |
| 21 | `Y1300 S1` | `swe_cr_1300_continental_middle_sect_league` | Thang Vô Tạ | Phất Y Cốc (`phat_y`) | `league / vassal_split / default` | The 1300 Southwest Trade Pact at Phất Y Valley (*Ước Thông Thương Tây Nam Tại Phất Y Cốc Năm 1300*) |
| 22 | `Y1312 S2` | `swe_cr_1312_ancient_ruin_starfall_vault` | Mạc Tam Phong | Tầm Kiếm Đường (`tam_kiem`) | `shared_stele / contested / default` | Re-Sealing the Exposed Ice-Sword Vault (*Niêm Phong Cổ Khố Băng Đỉnh Bắc*) |
| 23 | `Y1325 S3` | `swe_cr_1325_continental_demonic_tide` | Đàm Dạ Hỏa | Dạ Quang Môn (`da_quang`) | `covert_truce / tide_offensive / default` | The 1325 Eclipse Standoff Along the Trade Roads (*Đêm Nguyệt Thực Năm 1325 Giằng Co Trên Thương Lộ*) |
| 24 | `Y1345 S1` | `swe_cr_1345_continental_golden_tide` | Văn Thanh Lê | Lê Hoa Am (`le_hoa`) | `harmonized_tide / steppe_tide / default` | The 1345 Spirit-Tide Renews the Middle Houses (*Đại Triều Linh Khí Năm 1345 Chấn Hưng Khối Trung Môn*) |

### 4.3 100 Deepened Places, 24 Middle-Sect Hooks & 12 Historical Chronicles
- **100 Deepened Places (`world_place_lore.json`, 100% EN/VI):** Uniformly distributed at **exactly `5` places per region across all `20/20` continental regions** (*Cô Vụ Đảo, Cô Yên Mạc, Cửu Khúc Xuyên, Dao Quang Lĩnh, Hàn Sương Châu, Kinh Trập Sơn, Lãnh Nguyệt Lâm, Ngư Ca Xuyên, Ngọc Hành Sơn, Ngọc Hồ Sơn, Thanh Loan Lĩnh, Thiên Tuyền Nguyên, Thu Thủy Loan, Thâm Tùng Hải, Thê Ngô Lĩnh, Tiêu Vũ Lâm, Triêu Dương Nguyên, Trường Thiên Nguyên, Tuyết Hỏa Giác, Đan Huyệt Châu*) — covering `32` middle-sect seats (`minor_seat`), `16` ruins, `14` cities, `11` spirit veins, `5` markets, `4` lakes, `3` gorges, `3` islands, `2` hot springs, `2` peaks, `2` volcanoes, and `6` specialty landmarks (`forest`, `town`, `mine`, `beast_lair`, `lava_vent`, `lightning_wood`).
- **24 Middle-Sect Interactive Hooks (`ev_mid_01..24`):** Spanning `on_arrive` (`11`), `interaction` (`6`), `on_travel_stretch` (`4`), `on_season_start` (`3`), and `on_talk` (`1`) — covering Red-Bean tea under banana shade, Đà Linh night-glowing cups, Thu Phần bamboo-grave poem-slips, Hồng Lô snow-hearth quenching, Minh Loan acoustic bells, Trúc Thực golden bamboo-seed drying, Lê Hoa frozen-lightning bell, Ngạo Tuyết plum-blossom blades, Sương Tùng frost-pine lanterns, Nam Phố cloud rafters, Vọng Triều low-tide salvage, Lễ Tuyền dawn-spring draughts, Mục Vân colt-breaking, Cửu Cao crane-watch, Tầm Kiếm red-ink trails, Bách Vũ messenger hawks, Thối Tinh nameless steel, auction-screen silver bells, Ngư Ca ferry tolls, Họa Tinh star-armillary tremor, rain-lashed border guides, Year-1200 teahouse whispers, sealed sect dispatches, and market crisis rumours.
- **12 Pre-1200 Middle-Sect Chronicles (`N-mid-01..12`, Years `745–1193`, `0` bare Hán-Việt violations):**
  - `N-mid-01` (`Y745`, oath) Mục Vân Trang courier-steed pact with Lạc Hà · `N-mid-02` (`Y795`, trade) Lãng Đào Môn & Tùng Đào northern ferry tariff charter · `N-mid-03` (`Y848`, craft) Bình Thủy Môn *Hải Đồ Giao Thủy* strait charts · `N-mid-04` (`Y892`, rite) Nam Phố Đường & Lễ Tuyền medical-talisman exchange · `N-mid-05` (`Y918`, trade) Hồng Đậu Trang & Thính Vũ covert poison-herb network · `N-mid-06` (`Y965`, seal_laid) Thu Phần Các four soul-calming pillars · `N-mid-07` (`Y1015`, council) Dạ Quang Môn & Băng Tâm desert-well truce · `N-mid-08` (`Y1055`, item_made) Thối Tinh Môn star-iron halberds for Thiên Xu · `N-mid-09` (`Y1095`, trade) Trúc Thực Viên & Phượng Minh 60-year bamboo-seed reserve · `N-mid-10` (`Y1132`, duel) Phất Y Cốc & Chân Kim Các nameless Can Tương blade oath · `N-mid-11` (`Y1166`, oath) Ngạo Tuyết Phái plum-blossom swords presented to Tùng Đào · `N-mid-12` (`Y1193`, festival) Bách Vũ Các red-wing hawk & banner muster ahead of Year 1200.

---

## 5. Portrait Cost & Visual QC Breakdown (Act II & Combined Act I + Act II)

All portraits were generated on **`gpt-image-2`**, **`low`** quality (`1024×1536`), with the `36` Pillar B phase variants image-conditioned on each character's existing `p0` portrait to preserve facial identity across decades of aging.

| Phase / Batch | Cost Log | Unique Keys | Initial Calls | Repaints | Total Calls | Text In Tokens | Image In Tokens | Output Image Tokens | Est. Cost (USD) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **Act II** · `x-act2_existing_1` | [`cost_log.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/asset-pipeline/portraits/out/authored/x-act2_existing_1/cost_log.json) | `18` (`9` × `__p1`/`__p2`) | `18` | `4` (`ly_khe_thu__p1/p2`, `kha_thanh_mieu__p1/p2`) | `22` | `25,762` | `33,792` | `3,476` | `$0.5104` |
| **Act II** · `x-act2_existing_2` | [`cost_log.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/asset-pipeline/portraits/out/authored/x-act2_existing_2/cost_log.json) | `18` (`9` × `__p1`/`__p2`) | `18` | `0` | `18` | `20,773` | `27,648` | `2,844` | `$0.4161` |
| **Act II** · `x-act2_middle_sects` | [`cost_log.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/asset-pipeline/portraits/out/authored/x-act2_middle_sects/cost_log.json) | `16` (`16` base) | `16` | `3` (`ky_ngao_mai`, `mac_tam_phong`, `vu_thanh_tuyen`) | `19` | `17,798` | `0` | `3,002` | `$0.1851` |
| **Act II Subtotal** | — | **`52` portraits** | **`52`** | **`7` repaints** | **`59` calls** | **`64,333`** | **`61,440`** | **`9,322`** | **`$1.1116` (`~$1.11`)** |
| **Act I Subtotal** (`3` batches) | [Act I Report](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/overnight-content-depth-2026-12-05.md#L218-L223) | `68` portraits | `68` | `3` repaints | `71` calls | `107,235` (combined in) | — | `11,218` | `$1.0201` (`~$1.02`) |
| **Combined Act I + Act II Total** | — | **`120` portraits** | **`120`** | **`10` repaints** | **`130` calls** | **`233,008` total in** | — | **`20,540` out** | **`$2.1317` (`~$2.13`)** |

- **Installation & Parity Gate (`python -I tools/asset-pipeline/portraits/install_authored.py --check`):**
  - `authored portraits 2086; installed now 2086 (phase variants 72); cast webp with no authored portrait: none` (`0` orphans, `0` missing `.import` sidecars).
- **Act II Visual QC Contact Sheets:**
  - [`portraits-existing-1-9-contact.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act2-content-2026-12-05/portraits-existing-1-9-contact.png)
  - [`portraits-existing-10-18-contact.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act2-content-2026-12-05/portraits-existing-10-18-contact.png)
  - [`portraits-middle-sects-16-contact.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act2-content-2026-12-05/portraits-middle-sects-16-contact.png)

---

## 6. Full Verification Receipts (Serial Execution — Zero Overlapping Godot Processes)

### 6.1 Full GdUnit4 Regression Suite (`python -I tools/run-tests-balanced.py --all --jobs 10` + `--isolate`)
- **Full Parallel Run (`--all --jobs 10`):**
  - Scope: **`351` units / `2,758` cases** across **`64` buckets**, wall **`376.0 s`** (serial sum `3,465.0 s`, **`9.22×`** speedup), `0` errors, `0` orphans.
  - Result: **`62/64` buckets passed immediately** with **zero logic, data, count, schema, or Act II regressions** (`scripted_world_events_and_life_portraits_test.gd`, `dao_do_mastery_test.gd`, `cast_builds_test.gd`, `quest_balance_probe_test.gd`, `plant_plan_and_retreat_until_ripe_test.gd`, and all combat/world native parity suites green on first pass).
  - Two `< 50 ms` live-locale-switch micro-timing assertions missed by a few milliseconds under 10-way parallel Godot CPU contention and were re-verified serially in `--isolate`:
    1. `B12` — [`ui_l10n_ime_refresh_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/l10n/ui_l10n_ime_refresh_test.gd): `53.28 ms` vs `50.0 ms` under `--jobs 10` → **`4/4` PASS in `--isolate` (`17.2 s`)**.
    2. `B33` — [`live_locale_switch_and_w8_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/l10n/live_locale_switch_and_w8_test.gd): `56.428 ms` vs `50.0 ms` under `--jobs 10` → **`6/6` PASS in `--isolate` (`19.6 s`)**.
- **Final Verdict:** **`351/351` units · `2,758/2,758` cases · `64/64` buckets · `0` errors · `0` failures · `0` orphans (`0` test edits required).**

### 6.2 150-Year Live Scripted-World Probe (`probe_scripted_world_70y.gd -- --years=150`)
- Seed `101`, Years `1200 → 1350` (`65.9 s`, `exit 0`):
  - **Scripted Events:** **`total=108 | due=108 | fired_branch=108 | skipped_dead=0 | skipped_no_branch=0 | missed_due=0`**.
  - **Young Seeds (`16/16`):** `advanced_realm=16 | saw __p1=16 | saw __p2=16` (all `16/16` alive at age `165–169`; `bach_ngung_lo` `R0→R4`, `tham_chieu_anh` `R1→R3`, `trieu_xich_ha` `R0→R3`, `cu_van_do` `R0→R3`, remaining 12 `R0/R1→R2`).
  - **Existing Young Cast (`18/18`):** `advanced_realm=18 | saw __p1=18 | saw __p2=18` (all `18/18` alive at age `166–178`, all `18/18` reached `R3` Nguyên Anh, all `18/18` saw `p0 → __p1 → __p2`).
  - **Total Live-Aging Cast Verified:** **`34/34`** transitioned smoothly through all three painted life phases (`p0 → __p1 → __p2`).
  - **150-Year Macro Invariants:** `|gap|_max = 5.035e-7`, `d_scale in_band=true`, `living=5,000`, `sects_active=52`, `great_sects_active=7`, `collapsed=[]` → **`PROBE VERDICT: PASS`**.

### 6.3 2-Seed 60-Year Macro Economy Check (`world_sim.gd`)

| Metric (`--years 60 --ratings off --out none --json`) | Seed `101` (`1200 → 1260`) | Seed `202` (`1200 → 1260`) | Status |
|---|---:|---:|---|
| Simulation throughput (`ms_per_season`) | `86.22 ms/season` | `84.20 ms/season` | **PASS** |
| `d_scale_in_band` (`[0.50, 2.00]`) | **`true`** (`0.6098..1.8599`) | **`true`** (`0.6097..1.8598`) | **PASS** |
| `d_scale` (`beast / herb / ore / special`) | `0.6098 / 1.7486 / 1.8281 / 1.8599` | `0.6097 / 1.7316 / 1.8312 / 1.8598` | **PASS** |
| `|gap|_max` (MoneyLedger conservation) | **`3.928e-7`** (`240/240` zero-gap) | **`4.139e-7`** (`240/240` zero-gap) | **PASS** |
| `ac_re_37_violations` | **`0`** | **`0`** | **PASS** |
| `hoard_violations` (`max_ratio` / `70` windows) | **`0`** (`0.819`) | **`0`** (`0.813`) | **PASS** |
| Collapsing great sects | **`0 / 7`** (`7/7` `thriving`) | **`0 / 7`** (`7/7` `thriving`) | **PASS** |
| `s1` (*Thiên Xu Tông*) health at `Y1260` | **`thriving`**, `11` holdings, `8` vassals, treasury `119,877.6`, `0` wars | **`thriving`**, `11` holdings, `8` vassals, treasury `114,378.7`, `0` wars | **PASS** |
| Living cultivators (`end / min`) | `5,000 / 4,999` | `5,000 / 4,999` | **PASS** |

### 6.4 L10n CI (with Godot `font_check`), Compendium, Portrait Parity & Headless UI Crawler
- **Full L10n CI (`python -I tools/l10n/run_l10n_ci.py`):** **`PASS` (`exit 0`)** — `C_ui(vi/en)=1.0000/1.0000 (3,940 keys)` | `C_data_P0(vi/en)=1.0000/1.0000 (11,348 recs)` | `C_data_P1(vi/en)=1.0000/1.0000 (7,061 recs)` | `K_collision=0` | `world_history_bare_hv=0/1,009` | `data_bin_l10n_bytes=0` | `preset1_ok=True` | `G_tofu=0` | `H_ratio=[1.4375, 1.5000]` | `bbox_clips=0` | `violations=0`.
- **Compendium Verification (`python -I tools/site/verify_site.py`):** **`29/29 PASS` (`0` failures)** — `28` site files (`23.35 MB`) + `4,448` media files (`729.52 MB`) = `4,476` files (`752.86 MB`); `2,014` characters (`1,832` living + `161` dead + `21` beasts), `1,853` rated, `1,009` history events (`7` great + `43` minor + `11` fallen sects), `5,050` searchIndex deep-links, Node VM `EntityTooltip` `11/11` types resolved (`0` undefined/NaN).
- **Portrait Parity (`python -I tools/asset-pipeline/portraits/install_authored.py --check`):** **`PASS` (`exit 0`)** — `2,086/2,086` installed (`72` phase variants, `0` orphans).
- **Headless UI Crawler (`tools/qa/crawl_ui.gd` → [`ui-crawl-act2-2026-12-05.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act2-content-2026-12-05/ui-crawl-act2-2026-12-05.json)):** **`PASS` (`exit 0`)** — **`632` screens visited**, **`runtime_findings=0`**, **`orphan_delta=0`**, **`raw_l10n_key=0`** (`36` text findings are strictly expected synthetic `placeholder_art` tooltips in `Window:rankings:populated`; `9` layout findings are expected empty-bar/empty-log `zero_size` controls before fill).

### 6.5 Fresh Playable Windows Release Export & Boot Receipt
- **Export Command:** `"C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . --export-release "Windows Desktop" build/windows/TenThousandDaos.exe` → **`exit 0`** in **`66.40 s`**.
- **Exported Artifacts (`build/windows/`):**

| File | Exact Size (Bytes) | Timestamp (Local) |
|---|---:|---|
| `TenThousandDaos.exe` | `109,212,160` | `2026-12-05 09:08:41` |
| `TenThousandDaos.console.exe` | `188,928` | `2026-12-05 09:08:41` |
| `TenThousandDaos.pck` | `2,394,357,660` | `2026-12-05 09:09:27` |
| `fight_core.windows.template_release.x86_64.dll` | `2,016,256` | `2026-12-05 09:09:28` |
| `world_core.windows.template_release.x86_64.dll` | `834,560` | `2026-12-05 09:09:28` |

- **Boot Checks (Synchronous Serial Runs):**
  - `build/windows/TenThousandDaos.exe --headless --quit-after 5` → **`exit 0`**, `0` script/PCK/GDExtension errors.
  - `build/windows/TenThousandDaos.console.exe --headless --quit-after 5` → **`exit 0`**, `0` script/PCK/GDExtension errors (only expected `DirAccess` notices for unpopulated optional `res://assets/audio/*` subdirectories owned by the separate audio thread).
