# Post-Sprint-1 Build-Enabler Triage Funnel & 5-Batch Candidate Pack

> **Generated Deterministically By:** `python -I tools/design/world/triage_wishlist_funnel.py --write`  
> **Machine-Readable Pack:** [`triage_candidates.json`](triage_candidates.json)  
> **Live Post-Sprint-1 Scope:** `502` Handcrafted Reviewed Builds (`10,200` advisor pitches) + `1,833` Living Builds evaluated live via `assign_build_levels.py` & `lint_compiled_builds.py` (`LINT-B01..B25`).

---

## 1. Live Post-Sprint-1 Baseline Reality (NOT Pre-Sprint-1)

| Cohort | Total | `apex` | `high` | `solid` | `partial` | `trap` | Live `P0` Builds | Live `P1` Builds | `P0 / P1 / trap` | `0`-Ward | `0`-Reserve |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Reviewed Handcrafted** | **502** | 97 | 162 | 88 | 54 | 101 | **92** | **221** | **280** | 494 | 496 |
| **All Living Builds** | **1,833** | 106 | 448 | 450 | 279 | 550 | **467** | **404** | **854** | 1,825 | 1,827 |

- **Remaining Live `P0 ENGINE_SYSTEM_GAP`s (`2`):** `on_thu_dang` (`LINT-B24`: Wall-Mode Self-Disable: default Wall-mode `bind-the-flame` prevents seals from breaking, disabling `The Lamp Flares` on a low-damage bar.), `yen_thinh_dang` (`LINT-B24`: Wall-Mode Self-Disable: default Wall-mode `bind-the-flame` prevents seals from breaking, disabling `The Lamp Flares` on a low-damage bar.)
- **Heroines Still in Generic Gear (`named_gear == 0`):** `22 / 22`.

---

## 2. Exact 4-Bucket Breakdown (Mutually Exclusive, Sum = `10,200`)

| Bucket | Pitches | Share | `new_arts_or_wards` | `new_items_or_sets` | `new_effects_or_systems` | Disposition |
|---|---:|---:|---:|---:|---:|---|
| **Bucket 1 — Solved by Sprint 1 (Archived)** | **144** | 1.41% | 0 | 23 | 121 | Archived (shipped in `98ad1c22c`: `0.1–0.6` + `+Q`) |
| **Bucket 2 — True `P0/P1` Build Unbrickers** | **3,527** | 34.58% | 1,877 | 990 | 660 | Deduplicated into **Batches A–E** (live `P0`/`P1`/`trap` builds) |
| **Bucket 3 — Multi-Build Archetype Unlockers** | **2,476** | 24.27% | 1,344 | 641 | 491 | Deduplicated into **Batches A–E** (`>= 3` builds or Flagships) |
| **Bucket 4 — One-Off Flavor Icebox** | **4,053** | 39.74% | 817 | 1,493 | 1,743 | Archived cleanly in Icebox (healthy/single-NPC flavor) |
| **TOTAL** | **10,200** | **100.00%** | **4,038** | **3,147** | **3,015** | Exact sum verified (`B1 + B2 + B3 + B4 = 10,200`) |

### Bucket Sub-Breakdowns
- **Bucket 1 by Sprint 1 Slice:** `+Q`: `13` · `0.1`: `37` · `0.2`: `9` · `0.3`: `19` · `0.4`: `33` · `0.5`: `11` · `0.6`: `22`
- **Bucket 2 by Post-S1 Defect Tier:** `on_p0_builds`: `1,665` · `on_p1_builds`: `1,699` · `on_trap_non_p0_builds`: `163`
- **Bucket 3 by Qualification Path:** `flagship_heroine_or_sect_head_mechanic`: `469` · `matched_multi_build_candidate`: `2,007`
- **Bucket 4 Icebox Sub-Breakdown:** `pure_lore_quest_audio_flavor`: `19` · `single_build_flavor_on_healthy_build`: `3,233` · `single_build_flavor_on_partial_0p0_build`: `560` · `unmatched_one_off_flavor_on_p1_or_trap`: `241`

---

## 3. Raw 5-Batch Candidate Pack Summary (`86` Candidates Ready for 4-Chair `/swarm`)

| Batch | Domain | Candidates | Attributed Pitches |
|:---:|---|---:|---:|
| **Batch A** | Wards & Reserve Arts | **16** | 1,915 |
| **Batch B** | Active Arts, Weapon Loops & Missing Tag Kits | **18** | 929 |
| **Batch C** | Build-Around Keystones (`Upside + Closes`) | **22** | 333 |
| **Batch D** | Heroine Signature Relics, Missing Spirit Beasts, Blank Relics & De-Cloning Sets | **14** | 1,261 |
| **Batch E** | Remaining Engine Primitives & Tier 4 In-Game Godot UI/HUD Upgrades | **16** | 237 |
| **TOTAL** | **All 5 Triage Batches (`A–E`)** | **86** | **4,675** |

---

## Batch A — Wards & Reserve Arts (`16` Candidates)

Filling the `494 / 502` zero-ward and `496 / 502` zero-reserve void across Drain, Cast, Reactive, `t=0` Anchor, Element, Soul, Music, Alchemy, Formation, Blood, and Companion wards & reserves.

| ID | Candidate (EN / HV) | Raw Pitches | Matched Builds | Post-S1 `P0/P1/trap` Unbricked | Post-S1 `trap` | Sample Unbricked `cast_id`s | Reuse | Layer |
|:---:|---|---:|---:|---:|---:|---|:---:|:---:|
| **A1** | **Drain Ward — Pear-Blossom Frost Veil (Ice / Cold Ward)** (*Lê Hoa Sương Màn (Băng Hấp Hộ Thuẫn)*) | 145 | 66 | **35** | 11 | `ho_tieu_dam`, `cat_chau_nuong`, `kha_toan_chau`, `mong_thuy_huong` | `Archetype` | `Data-Only JSON` |
| **A2** | **Cast Ward — Simmer-Lid Wood & Alchemy Ward** (*Văn Hỏa Ổn Đỉnh Hộ (Mộc / Đan Thi Pháp Thuẫn)*) | 374 | 188 | **103** | 27 | `kim_tich_phuc`, `luc_ke_dien`, `mai_lo_tuyet`, `on_thuc_ha` | `Broad` | `Data-Only JSON` |
| **A3** | **Reactive / Counter-Thorns & Overheal-Reflect Ward** (*Thiết Phản Chấn Hộ (Phản Kích / Hoàn Thương Thuẫn)*) | 127 | 106 | **65** | 30 | `gia_chi_lo`, `doi_hau_cam`, `kim_tich_phuc`, `tang_bach_thong` | `Broad` | `Data-Only JSON` |
| **A4** | **t=0 Cornerstone Anchor Reserve & Earth Formation Ward** (*Khai Trận Định Thạch (Thổ / Trận Pháp Khởi Chiến Trữ)*) | 329 | 155 | **85** | 25 | `doi_hau_cam`, `kim_tich_phuc`, `huong_thiet_lan`, `on_the_hoanh` | `Broad` | `Small C++ Hook` |
| **A5** | **Dipper-Metal & Sword-Parry Ward** (*Đẩu Bính Kim Hộ (Kim / Kiếm Hộ Thuẫn)*) | 220 | 102 | **60** | 24 | `hang_minh_sa`, `huong_thiet_lan`, `lieu_thinh_kim`, `on_song_ngoc` | `Archetype` | `Data-Only JSON` |
| **A6** | **Spirit-Parasol Canopy & Water/Mirror-Tide Ward** (*Linh Tán Thủy Màn (Thủy / Vũ / Kính Hộ Thuẫn)*) | 117 | 73 | **39** | 16 | `kha_toan_chau`, `lieu_thinh_kim`, `on_song_ngoc`, `bo_toa_tuyet` | `Broad` | `Data-Only JSON` |
| **A7** | **Glacier-Lock & Frozen-Tide Reserve Art** (*Băng Phong Tích Trữ (Băng / Thủy Trữ Thức)*) | 120 | 70 | **38** | 12 | `cat_chau_nuong`, `kha_toan_chau`, `on_the_hoanh`, `bo_toa_tuyet` | `Archetype` | `Data-Only JSON` |
| **A8** | **Hundred-Bell Eaves & Soul-Cadence Reserve Art** (*Bách Chung Thiềm Hưởng (Âm Luật / Thần Hồn Trữ Thức)*) | 80 | 53 | **29** | 11 | `on_tich_nhai`, `chuc_hieu_nghi`, `gian_thu_dich`, `hach_anh_ha` | `Archetype` | `Data-Only JSON` |
| **A9** | **Rest-as-Charge Silence Ward & Musical Cadence Ward** (*Hưu Thanh Tụ Hộ (Tĩnh Mặc / Âm Luật Hộ Thuẫn)*) | 48 | 25 | **15** | 5 | `on_song_ngoc`, `lien_thieu_nghi`, `van_nhan_huong`, `ninh_tich_dang` | `Archetype` | `Small C++ Hook` |
| **A10** | **Furnace Ash-Veil & Quench-Steam Fire Ward** (*Hôi Trần Luyện Hộ (Hỏa / Luyện Lô Hộ Thuẫn)*) | 107 | 65 | **35** | 16 | `doi_hau_cam`, `hang_minh_sa`, `chu_xich_thiet`, `chuc_hieu_nghi` | `Archetype` | `Data-Only JSON` |
| **A11** | **Blood-Ward & 1-HP Death-Refusal / Last-Breath Reserve** (*Huyết Màn Cự Tử (Huyết / Cự Tử Hộ Trữ)*) | 38 | 22 | **13** | 5 | `dam_da_hoa`, `mac_quy_khu`, `manh_da_vu`, `thang_vo_ta` | `Broad` | `Data-Only JSON` |
| **A12** | **Oath-Covenant & Radiant Sun-Stele Sanctuary Ward** (*Thệ Ước Quang Hộ (Quang / Ấn Quyết Hộ Thuẫn)*) | 39 | 27 | **18** | 8 | `trinh_quang_chieu`, `duong_minh_chinh`, `luc_thanh_sam`, `tham_trung_binh` | `Archetype` | `Data-Only JSON` |
| **A13** | **Grave-Veil & Dark Omen-Curse Ward** (*U Mộ Chú Màn (Ám / Chú Thuật Hộ Thuẫn)*) | 27 | 20 | **13** | 5 | `on_tich_nhai`, `doi_huyen_nghien`, `hinh_trong_son`, `tuong_bach_luyen` | `Archetype` | `Data-Only JSON` |
| **A14** | **Storm-Screen & Lightning-Arc Thunder Ward** (*Lôi Bình Chấn Hộ (Lôi Điện Phản Chấn Thuẫn)*) | 25 | 14 | **9** | 4 | `chu_tri_am`, `hua_thanh_diem`, `mac_quy_khu`, `nhieu_ha_loi` | `Archetype` | `Data-Only JSON` |
| **A15** | **White-Sail Veil & Wind Escape-Tempo Reserve** (*Bạch Phàm Tỵ Phong (Phong / Thân Pháp Trữ Hộ)*) | 65 | 45 | **29** | 6 | `gia_chi_lo`, `mai_lo_tuyet`, `hach_anh_ha`, `tham_chieu_anh` | `Archetype` | `Data-Only JSON` |
| **A16** | **Qi-Reservoir, Coin-Vault & Companion-Link Reserve Arts** (*Tích Linh / Đồng Tức Trữ Thức (Linh Lực / Linh Thú Trữ)*) | 54 | 46 | **29** | 9 | `kim_tich_phuc`, `kieu_man_lau`, `giai_van_tieu`, `hach_anh_ha` | `Broad` | `Data-Only JSON` |

---

## Batch B — Active Arts, Weapon Loops & Missing Tag Kits (`18` Candidates)

Unbricking live post-Sprint-1 `LINT-B04`, `LINT-B05`, `LINT-B07`, `LINT-B17`, `LINT-B19`, `LINT-B21`, `LINT-B22`, and `LINT-B25` failures plus missing weapon/tag loops.

| ID | Candidate (EN / HV) | Raw Pitches | Matched Builds | Post-S1 `P0/P1/trap` Unbricked | Post-S1 `trap` | Sample Unbricked `cast_id`s | Reuse | Layer |
|:---:|---|---:|---:|---:|---:|---|:---:|:---:|
| **B1** | **Rain-Veil Sword Cut (Non-loi Thunder/Rain Active Art)** (*Vũ Màn Kiếm Trảm (Phi Lôi Căn Kiếm Chiêu)*) | 9 | 15 | **14** | 13 | `lu_tan_ha`, `tuong_lau_thanh`, `kieu_man_lau`, `chu_tri_am` | `Broad` | `Data-Only JSON` |
| **B2** | **Elemental & Artisan Needle Suite (Fire / Rime-Pin / Herb-Pulse / Đào Sa)** (*Hỏa / Băng / Dược / Đào Sa Châm Pháp*) | 85 | 34 | **20** | 7 | `doi_hau_cam`, `doi_tam_nuong`, `lu_tan_chu`, `mai_le_tuyen` | `Broad` | `Data-Only JSON` |
| **B3** | **Grave-Lining, Darkness-Starter & Mind-Blanking Curse Arts** (*Mộ Lệ Chú / Ám Chú / Vong Âm Chú*) | 140 | 67 | **41** | 7 | `cat_chau_nuong`, `mai_lo_tuyet`, `on_tich_nhai`, `doi_huyen_nghien` | `Broad` | `Data-Only JSON` |
| **B4** | **Vermilion Brushstroke (c_art > 0 Brush / Ink Active Art)** (*Chu Sa Nhất Bút (Họa Bút Thực Sát Chiêu)*) | 62 | 32 | **19** | 8 | `gia_chi_lo`, `ta_tri_xuan`, `ta_quy_yen`, `ninh_hoa_van` | `Archetype` | `Data-Only JSON` |
| **B5** | **Aloud-Verse Chime (1.8s Fast Soul Cantrip)** (*Tụng Thanh Linh (Tốc Phát Thần Hồn Khúc)*) | 5 | 3 | **1** | 1 | `van_nhan_huong` | `Archetype` | `Data-Only JSON` |
| **B6** | **Cavalry Lance Charge & True Spear / Pole Arts** (*Thiết Kỵ Xung Thương (Thương / Trường Can Chiêu)*) | 78 | 32 | **23** | 8 | `trinh_quang_chieu`, `cuu_bat_ngu`, `do_tinh_ha`, `huong_van_chu` | `Archetype` | `Data-Only JSON` |
| **B7** | **Hunter's Volley & Pure Archery Bow Suite** (*Liệp Ưng Liên Tiễn (Cung Tiễn Chiêu Thức)*) | 48 | 25 | **10** | 3 | `chuc_hieu_nghi`, `diem_hai_tao`, `tong_thuy_vu`, `sam_van_nuong` | `Archetype` | `Data-Only JSON` |
| **B8** | **Staff-Flow & Artisan Con-Stick Arts** (*Hành Côn Lưu Pháp (Côn Bổng Chiêu Thức)*) | 13 | 7 | **4** | 0 | `ky_khinh_ma`, `uc_diep_thanh`, `dinh_van_do`, `phi_thoa_y` | `Archetype` | `Data-Only JSON` |
| **B9** | **Blood-Ink Writ (`blood-ink-canon`) & Ember-Quench Blood Sabre Arts** (*Huyết Mặc Thư / Phần Huyết Đao Pháp*) | 26 | 15 | **7** | 3 | `hang_minh_sa`, `dam_da_hoa`, `trieu_huyet_y`, `lieu_da_thai` | `Archetype` | `Data-Only JSON` |
| **B10** | **Evening-Market Fan, Non-Resetting Song & Zither/Bell Active Arts** (*Vãn Thị Phiến / Bất Đoạn Phượng Minh Khúc*) | 100 | 52 | **28** | 12 | `chu_binh_quan`, `chuc_hieu_nghi`, `cuu_bat_ngu`, `diem_hai_tao` | `Broad` | `Data-Only JSON` |
| **B11** | **Quench-Steam Valve, Venom-Detonator & Furnace Self-Burn Finishers** (*Thối Hỏa Khí Phạt / Độc Bộc / Lô Hỏa Quyền*) | 124 | 62 | **32** | 5 | `an_thanh_linh`, `chu_xich_thiet`, `tuong_bach_luyen`, `o_thiem_tu` | `Archetype` | `Data-Only JSON` |
| **B12** | **Repeatable Granary Refill & Lower-Layer Payoff Unlocks (Catch / Burning Thread)** (*Tái Khai Thương Lẫm / Thu Câu / Phần Tuyến*) | 21 | 14 | **9** | 4 | `luc_ke_dien`, `phong_kinh_sa`, `bo_toa_tuyet`, `phuong_lo_hoa` | `Archetype` | `Data-Only JSON` |
| **B13** | **Second T0 Starters & Stub-Rescue Active Arts (0-Offense / 1-Art / 0-Art Main)** (*Sơ Môn Nhị Thức (Cứu Bộ Chiêu Đơn / Vô Công)*) | 17 | 34 | **27** | 20 | `gia_chi_lo`, `ho_tieu_dam`, `doi_hau_cam`, `kim_tich_phuc` | `Broad` | `Data-Only JSON` |
| **B14** | **Quick Flaw-Strike & Fast-CD Debuff-Bridge Arts (LINT-B21 CD > Decay Fixers)** (*Tốc Kích Điểm Khuyết (Chiêu Nối Chu Kỳ Nhanh)*) | 14 | 9 | **7** | 6 | `doi_hau_cam`, `hang_minh_sa`, `lieu_thinh_kim`, `tuong_bach_luyen` | `Archetype` | `Data-Only JSON` |
| **B15** | **Oath-Seal, Frost-Tomb Seal, Radiant Sun-Stele & Plumb-Line Formation Arts** (*Thệ Ấn / Sương Mộ Ấn / Nhật Bi / Chuẩn Thằng*) | 62 | 36 | **25** | 14 | `trinh_quang_chieu`, `on_song_ngoc`, `duong_minh_chinh`, `tuong_lau_thanh` | `Broad` | `Data-Only JSON` |
| **B16** | **Ferry-Anchor, Cold-Geese / Breath-Held Sword, White-Sail & Mist-Axe Lạc Hà Arts** (*Thiết Mão Trụy / Hàn Nhạn Kiếm / Bạch Phàm / Vụ Phủ*) | 71 | 41 | **30** | 12 | `canh_truong_thien`, `doi_tam_nuong`, `hach_anh_ha`, `hinh_lac_nhan` | `Archetype` | `Data-Only JSON` |
| **B17** | **Tidal Surge Mana-Spender, Meltwater Ice-Sword & Canal-Skiff Omen Detonator** (*Triều Dũng / Băng Huyệt Kiếm / Vận Hà Điềm Bộc*) | 34 | 19 | **9** | 1 | `yen_thinh_dang`, `lo_thu_ha`, `chuong_vu_cam`, `ho_tung_nguyet` | `Archetype` | `Data-Only JSON` |
| **B18** | **Abacus Barrage, Night-Market Hireling, Vault-Shears & Beast Pack-Fang Arts** (*Bàn Toán Liên Châu / Khố Tiễn / Bầy Thú Hợp Kích*) | 20 | 12 | **8** | 8 | `kieu_man_lau`, `giai_van_tieu`, `nhieu_ha_loi`, `phuong_lo_hoa` | `Archetype` | `Data-Only JSON` |

---

## Batch C — Build-Around Keystones (`Upside + Closes`) (`22` Candidates)

All `20` Part-B Keystones (`B1–B20`, with explicit Sprint 1 partial-overlap flags on `B1`/`B15`/`B20` for keep-vs-cut debate) plus `2` mined multi-build Keystones from `compiled_reviews.json`.

| ID | Candidate (EN / HV) | Raw Pitches | Matched Builds | Post-S1 `P0/P1/trap` Unbricked | Post-S1 `trap` | Sample Unbricked `cast_id`s | Reuse | Layer |
|:---:|---|---:|---:|---:|---:|---|:---:|:---:|
| **C1** | **[B1] Balanced Scales / Unbroken Counter [PARTIAL S1 OVERLAP: 0.2 rolled-poke fix]** (*Thiên Bình Bất Phá*) | 6 | 14 | **6** | 3 | `chu_binh_quan`, `chu_tinh_khu`, `cuu_bat_ngu`, `doan_moc_thinh` | `Archetype` | `Small C++ Hook` |
| **C2** | **[B2] Petrified Heartwood / Generating-Cycle Bridge** (*Hóa Thạch Tâm Mộc (Ngũ Hành Tương Sinh)*) | 5 | 13 | **10** | 3 | `chu_xich_thiet`, `mac_quy_khu`, `tan_tuyet_than`, `me_thanh_dai` | `Broad` | `Small C++ Hook` |
| **C3** | **[B3] Iron Covenant / Zero-Crit Verdict** (*Thiết Ước Bất Bạo*) | 14 | 15 | **8** | 6 | `trinh_quang_chieu`, `la_trung_tin`, `do_tinh_ha`, `nguy_thiet_luat` | `Broad` | `Data-Only JSON` |
| **C4** | **[B4] One Sword Only (Non-Stripping Single-Blade Keystone)** (*Độc Kiếm Vô Nhị*) | 14 | 10 | **8** | 6 | `co_da_lan`, `hinh_lac_nhan`, `mac_tam_phong`, `thang_vo_ta` | `Archetype` | `Small C++ Hook` |
| **C5** | **[B5] Keeper of the Shard (Incomplete-Set Keystone)** (*Thủ Tàn Bảo*) | 15 | 19 | **9** | 3 | `ta_tri_xuan`, `lang_hong_tieu`, `ninh_tich_dang`, `to_mo_van` | `Broad` | `Small C++ Hook` |
| **C6** | **[B6] Ledger of Coin, Debt & Short-Selling** (*Kim Tiền Khế Sổ*) | 21 | 21 | **10** | 4 | `tang_bach_thong`, `kieu_man_lau`, `nguy_thiet_luat`, `tu_binh_quyen` | `Archetype` | `Small C++ Hook` |
| **C7** | **[B7] Unbroken Cadence (Non-Resetting Musical Sequence Keystone)** (*Thiều Âm Bất Tuyệt*) | 8 | 10 | **7** | 6 | `mong_thuy_huong`, `gian_thu_dich`, `lien_thieu_nghi`, `lo_van_khanh` | `Archetype` | `Small C++ Hook` |
| **C8** | **[B8] Never Drawn Blood / Empty Mountain Stillness** (*Bất Kiến Huyết (Không Sơn Tĩnh Đạo)*) | 4 | 10 | **7** | 2 | `gia_chi_lo`, `chuc_hieu_nghi`, `thich_minh_thu`, `chau_phi_van` | `Broad` | `Small C++ Hook` |
| **C9** | **[B9] Mithridatic Vessel / Living Apothecary** (*Thường Độc Thành Thân*) | 12 | 18 | **5** | 1 | `o_thiem_tu`, `bien_van_tinh`, `duong_kho_chi`, `nghiem_linh_chi` | `Archetype` | `Small C++ Hook` |
| **C10** | **[B10] Endless Road, Steady Pace (Thin-Deck <=4 Arts Keystone)** (*Nhất Đạo Hành Viễn*) | 4 | 11 | **4** | 1 | `tham_chieu_anh`, `cat_doan_nhac`, `vien_co_yen`, `phi_thoa_y` | `Broad` | `Small C++ Hook` |
| **C11** | **[B11] Steeped to Saturation (Water Archmage Keystone)** (*Tẩm Thủy Thành Hải*) | 5 | 11 | **5** | 3 | `bo_toa_tuyet`, `doan_thuong_hai`, `mai_le_tuyen`, `su_pha_bang` | `Archetype` | `Small C++ Hook` |
| **C12** | **[B12] Arcane Flood / Overflow Reservoir** (*Hồng Thủy Tích Mạch*) | 2 | 8 | **3** | 3 | `bo_toa_tuyet`, `doan_thuong_hai`, `mai_le_tuyen` | `Archetype` | `Small C++ Hook` |
| **C13** | **[B13] Spiritual Aid of the Hundred Birds / Frozen Pack** (*Bách Điểu Đồng Mạch*) | 8 | 10 | **5** | 3 | `giai_van_tieu`, `sam_man_dang`, `tuong_bach_luyen`, `ung_hac_minh` | `Archetype` | `Small C++ Hook` |
| **C14** | **[B14] Blood-Debt Petrification / Asura's Blood-Price** (*Huyết Trái Thạch Hóa*) | 16 | 10 | **5** | 2 | `dam_da_hoa`, `trieu_huyet_y`, `do_liet_co`, `tao_mac_toan` | `Archetype` | `Small C++ Hook` |
| **C15** | **[B15] Mokou's Furnace / Tempered in One's Own Fire [PARTIAL S1 OVERLAP: 0.3 resist bypass]** (*Tự Phần Luyện Thể*) | 12 | 10 | **5** | 1 | `chu_xich_thiet`, `doi_liet_cuong`, `nhiep_tan_sa`, `tao_tan_kien` | `Archetype` | `Small C++ Hook` |
| **C16** | **[B16] Untaught Root Surge (Variant-Root Phys-as-Extra Keystone)** (*Tự Khai Dị Căn*) | 6 | 8 | **4** | 1 | `phuong_doan_vu`, `ly_hong_sa`, `uc_diep_thanh`, `ke_thinh_dao` | `Archetype` | `Small C++ Hook` |
| **C17** | **[B17] Gravity of the Mountain (Slow-Speed-to-More-Damage Keystone)** (*Sơn Nhạc Trọng Áp*) | 18 | 16 | **7** | 1 | `tuong_bach_luyen`, `su_pha_bang`, `dinh_van_do`, `nhiep_co_tan` | `Archetype` | `Data-Only JSON` |
| **C18** | **[B18] Dual-Resource Harmonic (Linh Lực <-> Thần Thức Alternation)** (*Khí Thần Cộng Chấn*) | 6 | 7 | **2** | 1 | `van_nhan_huong`, `co_ky_am` | `Archetype` | `Small C++ Hook` |
| **C19** | **[B19] Cold-Kept Vitality (Ice-Frozen HoT/Seed Keystone)** (*Hàn Bảo Sinh Cơ*) | 6 | 8 | **4** | 1 | `ve_tinh_han`, `luong_suong_tung`, `tham_han_giang`, `tiet_han_mai` | `Niche` | `Small C++ Hook` |
| **C20** | **[B20] Sound of Silence (Held-Rest Nuke Keystone) [PARTIAL S1 OVERLAP: 0.3 Held Rest charge]** (*Vô Thanh Thắng Hữu Thanh*) | 11 | 10 | **7** | 2 | `nhiep_vo_thanh`, `so_cuu_tieu`, `bao_thu_xuong`, `cu_dong_moc` | `Niche` | `Small C++ Hook` |
| **C21** | **[MINED-KS1] Unstruck Bronze, Unending Ring (Passive/Triggered Bell & Proc Crit Keystone)** (*Bất Kích Tự Minh*) | 17 | 15 | **8** | 5 | `ta_tri_xuan`, `an_thanh_linh`, `chuc_hieu_nghi`, `gian_thu_dich` | `Archetype` | `Small C++ Hook` |
| **C22** | **[MINED-KS2] Array Sovereign / Twin-Stance Harmony (Formation & Coexisting-Stance Keystone)** (*Trận Chủ Song Thế*) | 123 | 105 | **64** | 19 | `huong_thiet_lan`, `on_the_hoanh`, `on_thuc_ha`, `trinh_quang_chieu` | `Broad` | `Small C++ Hook` |

> **Sprint 1 Partial-Overlap Flags for Swarm Debate (Batch C):**
> - **`C1` (`B1` Balanced Scales):** Sprint 1 (`0.2`) already exempted *rolled common weapon pokes* from resetting counters; swarm must decide **Keep-as-Keystone** (protects against authored non-Metal wipes `LINT-B17` + grants `+10%`/cycle scaling) vs **Cut/Merge**.
> - **`C15` (`B15` Mokou's Furnace):** Sprint 1 (`0.3`) already shipped base *self-debuff resist bypass*; swarm must decide **Keep-as-Keystone** (`-50%` self-Burn damage + Fire leech/pen + overcapped Fire-res transfer) vs **Cut/Fold into Relic**.
> - **`C20` (`B20` Sound of Silence):** Sprint 1 (`0.3`) already shipped base *Held Rest charge banking*; swarm must decide **Keep-as-Keystone** (ward preservation + `40%` DR + `+40% MORE`/sec Force/Soul nuke) vs **Cut**.

---

## Batch D — Heroine Signature Relics, Missing Spirit Beasts, Blank Relics & De-Cloning Sets (`14` Candidates)

Heroine Wave 1 (`8`) & Wave 2 (`14`), the `10` Missing Bonded Spirit Beasts (`LINT-B08`), the `27` Standalone Effectless Named Relics + `tree:7790` (`LINT-B13`), `SYS-A11`/`A12` set systems, Humble Artisan bases, Sect De-Cloning sets, and Combat Pill Belt items.

| ID | Candidate (EN / HV) | Raw Pitches | Matched Builds | Post-S1 `P0/P1/trap` Unbricked | Post-S1 `trap` | Sample Unbricked `cast_id`s | Reuse | Layer |
|:---:|---|---:|---:|---:|---:|---|:---:|:---:|
| **D1** | **Heroine Signature Relic Wave 1 (8 Priority Broken/Trap Heroines)** (*Hồng Nhan Danh Khí — Đợt 1 (8 Vị Trọng Điểm)*) | 17 | 8 | **8** | 7 | `lang_hong_tieu`, `tham_tich_vu`, `tieu_lac_anh`, `to_cam_loan` | `Archetype` | `Data-Only JSON` |
| **D2** | **Heroine Signature Relic Wave 2 (14 Remaining Generic-Geared Heroines)** (*Hồng Nhan Danh Khí — Đợt 2 (14 Vị Còn Lại)*) | 29 | 14 | **8** | 2 | `lam_thuy_uyen`, `tham_chieu_anh`, `ly_hong_sa`, `hua_thanh_dao` | `Archetype` | `Data-Only JSON` |
| **D3** | **The 10 Missing Bonded Spirit Beasts (+ Live LINT-B08 Tamer Unbrickers)** (*Thập Đại Linh Thú Khuyết (Cứu LINT-B08)*) | 75 | 29 | **18** | 8 | `mai_lo_tuyet`, `giai_van_tieu`, `lam_thuy_uyen`, `muc_tiem_uyen` | `Broad` | `Data-Only JSON` |
| **D4** | **27 Standalone Effectless Named Relics + Empty Notable 7790 (Live LINT-B13)** (*Nhị Thập Thất Vô Hiệu Danh Bảo & Nút Rỗng 7790*) | 104 | 29 | **28** | 5 | `ta_quy_yen`, `kieu_man_lau`, `chu_tri_am`, `gian_thu_dich` | `Broad` | `Data-Only JSON` |
| **D5** | **Fractured-Regalia & Split-Authority Partial-Set Shards (SYS-A11)** (*Tàn Bảo Phân Quyền (Bộ Khuyết Hữu Hiệu)*) | 5 | 8 | **7** | 2 | `ta_tri_xuan`, `ninh_tich_dang`, `do_vo_cuu`, `do_liet_co` | `Broad` | `Small C++ Hook` |
| **D6** | **Hidden-Set Discovery & Secret-Lining Sets (SYS-A11)** (*Ẩn Bộ Ám Lót (Cơ Chế Phục Bút Pháp Bảo)*) | 6 | 5 | **5** | 2 | `on_tich_nhai`, `yen_thinh_dang`, `han_thuy_mac`, `tham_tho_bich` | `Archetype` | `Small C++ Hook` |
| **D7** | **Seasonal Relic Maintenance & Reweaving Sets (SYS-A11)** (*Tứ Quý Tu Bổ Bộ (Bảo Trì Theo Mùa)*) | 13 | 10 | **4** | 1 | `chu_xich_thiet`, `manh_luu_ly`, `cat_doan_nhac`, `thoi_tri_tiet` | `Niche` | `Small C++ Hook` |
| **D8** | **Crafting, Alchemy & Travel-to-Combat Bridge Relics (SYS-A12)** (*Luyện Khí Thông Chiến Bảo (Kỹ Nghệ Chuyển Chiến)*) | 78 | 39 | **10** | 4 | `ho_tieu_dam`, `on_song_ngoc`, `doi_tam_nuong`, `nguy_thanh_han` | `Broad` | `Small C++ Hook` |
| **D9** | **Humble Artisan, Clerk & Con-Artist Weapon Bases** (*Bách Công Phàm Khí (Toán Bàn / Họa Bút / Lục Lạc / Chùy)*) | 135 | 85 | **46** | 17 | `gia_chi_lo`, `hang_minh_sa`, `huong_thiet_lan`, `kha_toan_chau` | `Broad` | `Data-Only JSON` |
| **D10** | **Thiên Xu Tông De-Cloning & Nguyên Anh Elder Sets (la_trung_tin + LINT-B15)** (*Thiên Xu Phá Khuôn Bộ & Nguyên Anh Danh Khí*) | 89 | 52 | **29** | 13 | `phong_kinh_sa`, `trinh_quang_chieu`, `kieu_man_lau`, `la_trung_tin` | `Archetype` | `Data-Only JSON` |
| **D11** | **Lạc Hà Tông & Thính Vũ Lâu De-Cloning Signature Sets** (*Lạc Hà / Thính Vũ Phá Khuôn Bộ*) | 178 | 75 | **43** | 13 | `ta_quy_yen`, `canh_truong_thien`, `chu_tri_am`, `hach_anh_ha` | `Archetype` | `Data-Only JSON` |
| **D12** | **Phượng Minh, Minh Loan & Musical Lineage Signature Sets** (*Phượng Minh / Minh Loan Âm Bộ*) | 146 | 64 | **33** | 11 | `lieu_thinh_kim`, `an_thanh_linh`, `co_da_lan`, `doan_thuong_hai` | `Archetype` | `Data-Only JSON` |
| **D13** | **Ice, Wood-Cycle, Red-Sun & Blood/Tomb Sect De-Cloning Sets** (*Băng / Mộc / Nhật / Huyết Tông Phá Khuôn Bộ*) | 272 | 155 | **97** | 33 | `trinh_quang_chieu`, `lu_tan_ha`, `on_song_ngoc`, `duong_minh_chinh` | `Archetype` | `Data-Only JSON` |
| **D14** | **Bespoke Combat Pills, Poultices & Pill-Rider Relics (Belt Expansion)** (*Chiến Đan Dược Nang & Pháp Bảo Đan Dược*) | 114 | 48 | **21** | 5 | `luc_thanh_sam`, `nhieu_ha_loi`, `sam_man_dang`, `o_thiem_tu` | `Archetype` | `Data-Only JSON` |

---

## Batch E — Remaining Engine Primitives & Tier 4 In-Game Godot UI/HUD Upgrades (`16` Candidates)

Remaining Part-A engine hooks (`SYS-A04`, `SYS-A09`, `SYS-A10`), the last `2` live `P0 ENGINE_SYSTEM_GAP`s (`on_thu_dang`/`yen_thinh_dang`), `LINT-B12`/`LINT-B23` engine gaps, and all `10` Tier 4 Pre-Flight Sheet & Live Combat HUD upgrades (`UI #1–#10`).

| ID | Candidate (EN / HV) | Raw Pitches | Matched Builds | Post-S1 `P0/P1/trap` Unbricked | Post-S1 `trap` | Sample Unbricked `cast_id`s | Reuse | Layer |
|:---:|---|---:|---:|---:|---:|---|:---:|:---:|
| **E1** | **[SYS-A04] Overcap, Infinite-Duration, Overleech & Mana-Overflow / Archmage Hooks** (*Cơ Chế Vượt Ngưỡng, Vĩnh Cửu & Hồng Thủy Linh Lực*) | 45 | 35 | **17** | 6 | `bo_toa_tuyet`, `dam_da_hoa`, `diem_hai_tao`, `doan_thuong_hai` | `Broad` | `Med C++ System` |
| **E2** | **[SYS-A09] Non-Lethal / Disengage / Outlast / Con-Artist Win Modes & Pacifist Scoring** (*Cơ Chế Thắng Bất Sát / Thoát Thân / Thủ Thắng*) | 36 | 31 | **23** | 6 | `gia_chi_lo`, `cat_chau_nuong`, `tang_bach_thong`, `chuc_hieu_nghi` | `Broad` | `Med C++ System` |
| **E3** | **[SYS-A10] Virtual Cost Credit (Free-Pay Synergy Hook)** (*Cơ Chế Tín Dụng Hư Phí*) | 2 | 4 | **3** | 2 | `dam_da_hoa`, `trieu_huyet_y`, `hang_da_boi` | `Archetype` | `Small C++ Hook` |
| **E4** | **bind-the-flame Wall-Mode vs. Fuse-Mode Toggle (Last 2 Live P0 ENGINE_SYSTEM_GAPs!)** (*Công Tắc Tường / Ngòi Trói Lửa (Diệt 2 P0 Engine Cuối)*) | 18 | 5 | **2** | 2 | `on_thu_dang`, `yen_thinh_dang` | `Niche` | `Small C++ Hook` |
| **E5** | **Legal Multi-Stance Coexistence & Stance-Slot Policy Engine (32 Live P1 LINT-B12 Builds)** (*Hệ Thống Cộng Tồn Đa Thế (32 Lối Tu LINT-B12)*) | 17 | 42 | **40** | 6 | `duong_minh_chinh`, `doi_huyen_nghien`, `hinh_trong_son`, `luc_tien_phong` | `Broad` | `Small C++ Hook` |
| **E6** | **False-Clean Scoped-Mod & Residual Engine-Gap Cleanup (41 LINT-B23 + 10 P1 B03 + 1 B25)** (*Hoàn Thiện Kiểm Chứng Mod Chiêu 0 Sát Thương & Khoảng Trống Engine*) | 8 | 48 | **44** | 6 | `mai_lo_tuyet`, `do_suong_nhi`, `manh_da_vu`, `nhiep_van_dao` | `Broad` | `Small C++ Hook` |
| **E7** | **[UI #1] Pre-Flight Red/Amber Keystone Override Strikethroughs & only_tag Card Slashes** (*UI #1 — Gạch Đỏ Keystone & Thẻ Chiêu Bị Lược*) | 5 | 9 | **8** | 6 | `trinh_quang_chieu`, `la_trung_tin`, `luc_tien_phong`, `mac_quy_khu` | `Broad` | `Godot UI/HUD` |
| **E8** | **[UI #2] Pre-Flight Red Variant-Root Padlocks & 0-Damage Bar Banners** (*UI #2 — Khóa Đỏ Dị Căn & Cảnh Báo Vô Công*) | 6 | 7 | **7** | 6 | `gia_chi_lo`, `kim_tich_phuc`, `huong_thiet_lan`, `lu_tan_ha` | `Broad` | `Godot UI/HUD` |
| **E9** | **[UI #3] Pre-Flight Live 'Matches X Arts' & Phantom-Tree Pills** (*UI #3 — Nhãn Khớp Chiêu Trực Tiếp & Nhánh Ảo*) | 12 | 16 | **14** | 11 | `on_tich_nhai`, `duong_minh_chinh`, `kieu_man_lau`, `chu_binh_quan` | `Broad` | `Godot UI/HUD` |
| **E10** | **[UI #4] Pre-Flight Self-Interference, Charge-Poacher, Clock Chips & 'Coexists' Badge** (*UI #4 — Thẻ Xung Đột Chu Kỳ & Nhãn Cộng Tồn*) | 14 | 18 | **13** | 5 | `on_song_ngoc`, `duong_minh_chinh`, `lien_thieu_nghi`, `lo_van_khanh` | `Broad` | `Godot UI/HUD` |
| **E11** | **[UI #5] One-Glance 3-Line 'Battle Readout' Sheet Header** (*UI #5 — Khung Đọc Chiến Thuật 3 Dòng*) | 2 | 2 | **2** | 0 | `nhac_thuan_nhuong`, `ly_han_bich` | `Broad` | `Godot UI/HUD` |
| **E12** | **[UI #6] Live Combat HUD — Calibrated HP/Qi Threshold Notches & Shattering 1-HP Pips** (*UI #6 — Khắc Ngưỡng Huyết/Khí & Ngọc Cự Tử 1 HP*) | 10 | 12 | **5** | 2 | `luc_ke_dien`, `dam_da_hoa`, `nhiep_tan_sa`, `cu_thuy_bach` | `Broad` | `Godot UI/HUD` |
| **E13** | **[UI #7] Live Combat HUD — Dedicated Encounter Clock Widget (Dusk / Hours / Grain Rain)** (*UI #7 — Đồng Hồ Trận Đấu & Canh Giờ*) | 18 | 10 | **4** | 1 | `mac_quy_khu`, `lo_xuong_van`, `ve_van_co`, `thoi_tri_tiet` | `Broad` | `Godot UI/HUD` |
| **E14** | **[UI #8] Live Combat HUD — Max-6-Slot Resource Pips, Constellation Counters & Empower Reticles** (*UI #8 — Hạt Tích Lũy, Chòm Đẩu & Tâm Ngắm Cường Hóa*) | 33 | 31 | **14** | 3 | `on_song_ngoc`, `chu_binh_quan`, `ta_khac_thach`, `doan_moc_thinh` | `Broad` | `Godot UI/HUD` |
| **E15** | **[UI #9] Live Combat HUD — Composed Stillness Halo, Stance Banner & Mode/Silence Pill** (*UI #9 — Vầng Tĩnh Tâm, Biểu Ngữ Thế & Nhãn Tĩnh Mặc*) | 2 | 7 | **7** | 2 | `on_thu_dang`, `yen_thinh_dang`, `cu_dong_moc`, `quan_tich_am` | `Broad` | `Godot UI/HUD` |
| **E16** | **[UI #10] Live Combat HUD — Dual-Track HP/Soul Bar (Parity Notches) & Ward-Intent Icons** (*UI #10 — Thanh Song Hành Huyết–Hồn & Biểu Tượng Ý Định Hộ Thuẫn*) | 9 | 10 | **7** | 1 | `on_tich_nhai`, `bao_thu_xuong`, `tham_tho_bich`, `co_ky_am` | `Broad` | `Godot UI/HUD` |

---

## 4. Bucket 4 — One-Off Flavor Icebox Summary

All **`4,053`** archived pitches remain preserved inside `compiled_reviews.json` (zero data lost). Distribution by advisor: `autobattler-vet`: `676` · `game-master`: `876` · `lore-advisor`: `974` · `poe-vet`: `788` · `sts-vet`: `739`.

Representative Icebox samples:
- [an_thanh_linh | lore-advisor | new_effects_or_systems] Domain Network Unfolding (Vực Đạo Synergy): Allow formation-bell arrays like Vũ Linh Đường's to automatically count toward unfolding…
- [an_thanh_linh | poe-vet | new_items_or_sets] Bronze-Clapper Pendant (Đồng Thiệt Bội): Named charm whose effect makes The Line Is Tuned's 5-Slowed-Time Fire pour also inherit 100%…
- [an_thu_son | autobattler-vet | new_arts_or_wards] Ridge-Hound Hamstring (metal, companion, quick, cd 6s): commands Bất Phệ to lunge at an Exposed foe (right after Coiling Thrust's…
- [an_thu_son | autobattler-vet | new_items_or_sets] Kinh Trập Ridge-Hunter Pair (G2/G3 named set — Notched Iron Throwing-Coins + Wolf-Sinew Bracer): 2pc grants +12% crit chance on…
- [an_thu_son | autobattler-vet | new_effects_or_systems] Tier-0 Mechanical Mastery Bonus (Seasoned Rogue): grant builds running fully maxed Layer-6 Tier-0 canons a small +10% art-efficiency…
- [an_thu_son | game-master | new_arts_or_wards] Companion Counter — Ridge Hound's Lunge (Bất Phệ Phản Phệ): Triggers when Ân Thủ Sơn blocks a blow inside `iron-hide-stance`, sending…
- [an_thu_son | game-master | new_items_or_sets] Named G2 Rogue Curio — Tiger-Track Bone Whistle (Phục Hổ Cốt Địch): Grants +8% companion power and makes Bất Phệ's Metal strikes…
- [an_thu_son | game-master | new_effects_or_systems] Tier-0 + LK-Companion Benchmark Template: Use Ân Thủ Sơn (`1.009x` median) as the official balance benchmark for Trúc Cơ…
