# v2 Live Bug & Linter Ledger — *Ten Thousand Daos* (Final `n = 502`)

> **Status:** **COMPLETE FINAL DATASET — All `34 / 34` Waves (`w01–w34`, `502 / 502` Handcrafted Builds / `2,510` Advisor Reviews)**  
> *(Overall Mean `6.32` · Median `6.40` · Stdev `1.51` · Grades: **S:** `14`, **A:** `90`, **B:** `126`, **C:** `161`, **D:** `111` · Verdicts: `masterpiece: 38`, `strong: 147`, `solid: 136`, `flawed: 148`, `broken: 33`. Every `cast_id`, count, and dead-mod entry below is 100% ground-truth verified against `all_packets_data.json` + `compiled_reviews.json`.)*  
> **Owner:** `@systems-synthesizer` · **Ready For:** **9-Chair Scoring-System Redesign Roundtable** · **Companion Doc:** [CURATED-WISHLIST-ARCHITECTURE.md](CURATED-WISHLIST-ARCHITECTURE.md)

---

## 1. Executive Severity Matrix (All `502` Handcrafted Builds)

Across the entire **502-build** cast (`33` consensus `broken`, `148` `flawed`, `111` Grade `D`, `192` builds carrying `343` dead scoped mods), **20 distinct mechanical root-cause classes** explain virtually every build failure, progression break, and Elo distortion. Eliminating these 20 classes permanently requires **25 deterministic CI rules (`LINT-B01`..`LINT-B25`)** plus **6 targeted combat-engine patches**.

| Severity | Root-Cause ID | Bug / Failure Class | Verified Builds (`n = 502`) | Final Pass Delta (`w27–w34`) | Worst Impact Observed | Permanent CI Rule(s) |
|:---:|---|---|---:|---:|---|---|
| **P0** | `BUG-P0-01` | Compile-Time `only_tag` Art Stripping (`Ten Thousand Swords Return`) | **5** | `+0` | `to_duong_chi` (`2.60`, 8/13 arts deleted) | `LINT-B01` |
| **P0** | `BUG-P0-02` | Keystone Hard Self-Sabotage & Mutual Annihilation | **34** | `+0` | `trinh_quang_chieu` (`1.90`), `mac_van_thu` (`2.50`), `la_trung_tin` (`2.80`) | `LINT-B02`, `LINT-B03`, `LINT-B17` |
| **P0** | `BUG-P0-03` | 100%-Dead Named Set/Weapon Triggers, Wrong-Holder Relics & HP-vs-Soul Channel Catch-22 | **60** | `+9` | `on_tich_nhai` (`2.20`), `co_ky_am` (`4.70`), `tham_tho_bich` (`Add a Voice` Catch-22); `nham_do_han` (3rd stolen `Way-Out Knot`); `doi_tam_nuong` (0-needle 2pc); `mat_thu_ninh` (`-6% HP` lamp) | `LINT-B04`, `LINT-B18`, `LINT-B19`, `LINT-B24` |
| **P0** | `BUG-P0-04` | 0-Damage / 1-Art / 1-Use Floors, Zero-`c_art` Echo Starvation & Unscoped Dead Trees | **34** | `+16` | `gia_chi_lo` (`2.20`, 1 zero-dmg art!), `kim_tich_phuc` (`2.40`, 1 T0 art!), `luc_ke_dien` (1-use `Opened Granary`), `on_song_ngoc` (`3.00`, 0 matched), `12` unscoped dead heal trees (`phuong_lo_hoa`, `mong_thuy_huong`) | `LINT-B05`, `LINT-B06`, `LINT-B19`, `LINT-B22`, `LINT-B23` |
| **P0** | `BUG-P0-05` | Root-Locked & Off-Root Thunder Arts (`loi < 40`) | **12** | `+0` | `hua_thanh_diem` (`2.60`), `lu_tan_ha` (`2.80`), `kieu_man_lau` (`3.20`), `chu_tri_am` (`3.60`) | `LINT-B07` |
| **P0** | `BUG-P0-06` | Missing Spirit Beasts & Orphaned Companion Passives (`owned_beasts=[]`) | **31** | `+4` | `giai_van_tieu` (`3.30` broken — 4/4 dead companion tree w/ `scoped_mods_dead=0`!), `khau_thanh_thao`, `luc_truy_van` | `LINT-B08`, `LINT-B23` |
| **P0** | `BUG-P0-07` | Balance & Progression Outliers (`Verdant Cycle` Trúc Cơ Surge, `Ageless Pine`, Heal-Proc, Multi-Beast, LK Brutes) | **68** | `+20` | `bao_nham_tinh` (`2.55x`), `khuat_liep_nguyen` (`2.45x`), `ta_truc_quan` (`2.43x`), **`w27–w28` `11`-build `Verdant Cycle` inflation cluster!** | `LINT-B09` + Engine Caps |
| **P0** | `BUG-P0-08` | Impossible Clock Arithmetic (`min_time_to_N_casts`), Counter/Pan/Serve-a-Term/Sequence Resets & CD > Decay | **36** | `+7` | `van_nhan_huong` (`6.24s > 6.0s`), `lieu_thinh_kim` (`4.5s > 3.0s`), `15` Dipper wipes (`loc_bat_quy`, `mac_kinh_trap`), `doan_moc_thinh` pan-emptying `Fan Gust`, `au_duong_kien`/`khuc_liet_duong` `Serve a Term` breaks | `LINT-B17`, `LINT-B21`, `LINT-B24` |
| **P1** | `BUG-P1-01` | Systemic Dead Scoped Mods (`343` instances), `[kim]`-Bow Decapitation & Tag Splits | **192** | `+37` | `nhieu_ha_loi` (`9/11` dead), `sam_van_nuong` (`7/9` dead `[kim]` bow!), `ta_quy_yen` (`5/7`), `on_tich_nhai` (`0` matched/`5` dead), `emerald-haze` (`18x`), `pine-wave` (`16x`) | `LINT-B10` + Tag Normalization |
| **P1** | `BUG-P1-02` | Dormant / Unproccable Keystones (`Water Begets`, `Rising Tide`, `Heaven's Eye`, dead `Ageless Pine`) | **16** | `+0` | `trinh_quang_chieu` (`1.90`), `duong_minh_chinh` (`3.20`), `lich_huong_tram` (`5.50`) | `LINT-B03` |
| **P1** | `BUG-P1-03` | NPC Combat Pill Dependency (`Pill Smoke` / `Alchemist's Heart`) | **10** | `+0` | `o_thiem_tu` (`4.40`), `phung_xich_kim` (`4.70`), `ke_chu_sa` (`4.90`) | `LINT-B11` + Pill Belt |
| **P1** | `BUG-P1-04` | Stance Overwrites/Suppression, `1.0s coin-shot` Sabotage, `c_art=0` False-Clean & AI Bloat | **52** | `+10` | `giang_vong_pham` (8-art bloat), `nhiep_co_dang` (`+12%` Earth atk on `c_art=0`), `doi_liet_cuong` (`Cool Ash` blocks self-Burn), `on_song_ngoc`/`lam_tuyet_dieu` (`11` `coin-shot` builds) | `LINT-B12`, `LINT-B21`, `LINT-B23`, `LINT-B24` |
| **P1** | `BUG-P1-05` | Empty Notable (`7790`), Standalone Effect-Less Relics (`27`) & Pure-Penalty Relics (`1`) | **30** | `+4` | `tree:7790` (`manh_luu_ly`), `27` standalone effectless relics (`sam_van_nuong`, `ta_quy_yen`, `cu_van_ly`), `mat_thu_ninh` (`-6% HP` lamp) | `LINT-B13`, `LINT-B24` |
| **P1** | `BUG-P1-06` | Zero Compiled Wards / Reserve Arts Wasting Stat Budgets | **55** (`39`w / `16`r) | `+9` | `hua_thanh_diem` (`2.60`), `tang_bach_thong`, `mat_thu_ninh`, `on_sa_ngoc` | `LINT-B14` |
| **P1** | `BUG-P1-07` | `mao` Ship-Anchor Homograph & Missing `cung`/`thuong`/`con` Weapon Bases | **7** | `+0` | `han_truy_phong` & `tan_thien_ly` swinging 6s ship anchors; `hua_van_cung`/`sam_van_nuong` bow gap | `LINT-B20` + New Bases |
| **P1** | `BUG-P1-08` | **NEW:** Locked-Payoff Orphaned Stacks, Biographical Exclusions & Rigid `CongPhap.usable()` Lockouts | **7** | `+7` | `nham_do_han` & `phuong_lo_hoa` (`Catch` w/ `Landing the Fish` locked!), `tang_mong_kien` (missing `Burning Thread`), `huong_thiet_lan` (`[bang]` on "no Ice"), `quan_than_ngon` (locked out of family canon!) | `LINT-B25` + `adapted_copy` |
| **P2** | `BUG-P2-01` | Same-Sect Clone Templates (`45` exact multi-build clusters = **`165/502` builds, `32.9%`!**) | **165** | `+51` | Red Sun (`7`), Verdant Cycle (`6` + `5`), Thiên Xu Pivot (`6` + `5` + `5`), Lạc Hà (`6` + `5`), Phượng Minh (`5`), Winter Toll (`4`) | `LINT-B15` |
| **P2** | `BUG-P2-02` | 100% Generic Base Gear on Flagship Cast (`22` Heroines + `1` Nguyên Anh) | **23** flagship | `+0` | `mac_van_thu` (`2.50`), `lang_hong_tieu` (`2.60`), `yen_thinh_dang` (`4.00`) | `LINT-B16` |
| **P2** | `BUG-P2-03` | Non-Combat Notable Overload, Stage-2 Floor Collapse & Text Leaks | **60+** (`<25%` Elo) | `+12` | `on_song_ngoc` (`5.5%`), `on_tich_nhai` (`7.8%`), `doan_moc_thinh` (`12.0%`), `tieu_thu_tuyen` (`17.2%`), `phuong_lo_hoa` (`18.3%`), `sam_van_nuong` (`18.9%`) | `LINT-B16` + Text Audit |

---

## 2. Why Existing Static Linters Missed Every Class Above (Roundtable Summary)

Existing per-asset linters ([`lint_arts.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/arts/lint_arts.py), [`lint_items.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/items/lint_items.py), [`lint_dao.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/dao/lint_dao.py)) check schema and W-budgets **in isolation**, while [`assign_build_levels.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/assign_build_levels.py) and [`export_build_review_packets.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/export_build_review_packets.py) compute observational diagnostics (`scoped_mods_dead`, `only_tag_stripped_count`, `holder_matches`) without blocking errors or runtime semantic verification.

Crucially for the **Scoring Redesign Roundtable**, our full `n = 502` audit proves **`scoped_mods_dead == 0` is a massive false-clean trap**:
- `giai_van_tieu` (`3.30` broken, `w32`) reports **`scoped_mods_dead = 0`** while 4/4 tree notables (`companion_*`) and `Beast-bonded` are 100% dead with `owned_beasts = []`!
- `nhiep_co_dang` (`w32`) & `doi_liet_cuong` (`w33`) report **`scoped_mods_dead = 0`** because `attack_pct['tho']` matches a `c_art = 0` heal/utility art!
- `12` builds (`phuong_lo_hoa`, `mong_thuy_huong`, `kim_tich_phuc`, `lu_tan_ha`, `sai_thanh_phong`...) report **`scoped_mods_dead = 0`** while stacking `+12%` to `+29%` unscoped `healing_pct` with **zero healing arts**!
- `van_nhan_huong` (`w26`) reports **`scoped_mods_dead = 0`** while her 2pc `Read Aloud` window (`3` Soul casts in `6.0s`) mathematically lands at `6.24s`!
- `co_ky_am`, `tham_tho_bich`, `bao_thu_xuong`, and `on_tich_nhai` deadlock `Add a Voice` (requires HP drops on 100%-Soul kits) with zero static warnings!

---

## 3. P0 — Critical Mechanical Bugs & Self-Destructive Build Failures (`n = 502`)

### `BUG-P0-01` — Compile-Time `only_tag` Art Stripping (`Ten Thousand Swords Return`) · **5 Builds**
- `to_duong_chi` (`w03`, 8/13 stripped), `co_da_lan` (`w04`, 6/12), `thang_vo_ta` (`w01`, 3/9), `tu_khong_hac_nien` (`w05`, 2/6), `han_tu_nguu` (`w01`, 1-sword cap waste). **Rule: `LINT-B01`.**

### `BUG-P0-02` — Keystone Hard Self-Sabotage & Mutual Annihilation · **34 Builds**
- `Boundless Sea` OOM (`2`: `mac_van_thu` `2.50` 1.0% Heroine, `bui_phieu_binh`); `Heaven's Eye` 0-Exposed/`-30%` ward (`5`: `trinh_quang_chieu` `1.90` 0.5%, `duong_minh_chinh`, `ve_tinh_han`, `tu_nhat_minh`, `tham_chieu_anh`); `Keen Edge` deleting block or 0%-crit `weigh-the-heart` (`10`: `la_trung_tin` `2.80`, `nguy_thiet_luat` `-107` block, `do_tinh_ha`, `luc_tien_phong`, `duong_minh_chinh`, `mac_tam_phong`, `van_tu_khe`, `tan_dinh_hanh`, `to_duong_chi`, `doan_hi_hoa`); `Fire Feeds Fire` on 0-Burn/Quench (`4`: `lang_hong_tieu`, `tieu_lac_anh`, `chu_xich_thiet`, `dam_da_hoa`); `Open Sky` w/ 3 full artifacts (`3`: `chu_tinh_khu`, `tham_trung_binh`, `tu_nhat_minh`); `Overload`/`Glass Meridians`/`Hidden Moon` (`4`: `bien_chan_loi`, `khuc_thanh_dien`, `do_vo_cuu`, `trieu_huyet_y`); dead `Ageless Pine` `-25%` Fire tax (`lich_huong_tram` `w25` + `9` others); `Immovable`/`Layered Earth`/`Still Water`/`Nirvana`/`Blood Casting` conflicts (`10`). **Rules: `LINT-B02`, `LINT-B03`, `LINT-B17`.**

### `BUG-P0-03` — 100%-Dead Named Set/Weapon Triggers, Wrong-Holder Relics & HP-vs-Soul Catch-22 · **60 Builds** (`+9` in `w27–w34`)
- **Final Pass (`w27–w34`) Additions (`+9`):**
  - **`Add a Voice` Pure-Soul HP-Threshold Catch-22 (`4` of `5` `add-a-voice` builds!):** **`on_tich_nhai`** (`w33`, `2.20` broken, `0` matched/`5` dead!), **`co_ky_am`** (`w33`, `4.70`, + 0 curses for 2pc 1.70c drum echo + 4 dead mods!), **`tham_tho_bich`** (`w30`, `5.20`, 3/3 `c_art=0` + dead curse mods), joining `bao_thu_xuong` (`w16`, `4.90`).
  - **3rd Literal Stolen Cross-NPC Unique Relic (`holder=hoang_phu_duyen`):** **`nham_do_han`** (`w32`, `4.30`) joins `hua_thanh_diem` (`w16`, `2.60`) & `phong_bach_ke` (`w18`, `4.70`) wearing `mf-way-out-knot`!
  - **Dead Sets / Relics (`+5`):** **`doi_tam_nuong`** (`w31`, 2/2 `Pulled Tight` requires a `[needle]` art she lacks), **`mat_thu_ninh`** (`w30`, `3.90`, pure-penalty `-6% HP` unique lamp w/ 0 trigger + 3 dead `[talisman]` + jarring battle-axe), **`ta_quy_yen`** (`w27`, `3.00`, both `[talisman]` mods on unique Reed Brush dead + 3 dead Wood), **`nhieu_ha_loi`** (`w27`, `3.00`, `9/11` dead mods incl. unique Charcoal-Burner's Sword), **`sam_van_nuong`** (`w33`, `4.40`, `7/9` dead mods incl. unique `Snare-Wire Coins` `[kim]` + 4 bow notables on `phys/-` bow arts!).
- **Prior `w01–w26` Core (`51` builds):** `hinh_lac_nhan` (`6` dead `[sword]` + dead `Breath Held`), `vu_ngo_dong` (`ash-feather-gale` missing `[fan]`), `trieu_huyet_y` (missing `Blood-Ink Writ`), `phan_co_dang` (0 `[seal]` 3/3 `Digger's Kit`), `ninh_tich_dang` (4 dead Soul/Fire mods on *Wick Shears*), `do_vo_cuu` (3/3 dead unique hook), `lu_tan_chu`/`kien_vien_chi`/`mai_le_tuyen` (0 `[needle]`), `hach_anh_ha`/`mau_tri_vien`/`la_tu_vi`/`ta_cuu_duong` (0 `[fan]`/`fan-gust`), `can_tung_han` (0 Field/Flag/Curse), `huong_van_chu` (0 pole/Bound), `luc_thanh_sam` (missing `mountain-cleave`), `hinh_trong_son`/`giang_cuu_khuc` (missing `anchor-drop`), `thuong_bach_pham` (0 Sail), `do_xich_linh` (`Red Band` HP-waiver), `cong_ton_duan` (impossible 5x `True Line`), `hang_minh_sa`/`quan_phuc_thu`/`thu_van_trieu`. **Rules: `LINT-B04`, `LINT-B18`, `LINT-B19`, `LINT-B24`.**

### `BUG-P0-04` — 0-Damage / 1-Art / 1-Use Floors, Zero-`c_art` Echo Starvation & Unscoped Dead Trees · **34 Builds** (`+16` in `w27–w34`)
- **Zero-Damage AND Zero-Soul Floor (`gia_chi_lo` `#502`, `w34`, `2.20` broken):** Compiles with **1 zero-damage movement art** (`Lighter Than a Horse`, `c_art=0`), 0 weapon, 0 talismans, 2 dead `[moc]` mods! *(Total `zero_damage_and_zero_soul` kits across `502` = `14`, `+6` in `w27–w34`: `la_tiem_da`, `ke_thinh_dao`, `hau_bach_chu`, `cat_chau_nuong`, `cu_luc_truc`, `gia_chi_lo`; `cu_luc_truc` `w30` becomes the **5th** `cloud-in-the-pool` painter with 3/3 `c_art=0` alongside `tan_dao_anh`, `diep_to_quyen`, `me_phu_van`, `doi_kim_truc`!)*
- **Single-Art / Single-Use Kits (`5`):** `gia_chi_lo` (`w34`, 1 art), `kim_tich_phuc` (`w32`, `2.40` broken — 1 T0 art at Trúc Cơ s2 + `+12%` dead heal!), `ho_tieu_dam` (`w27`, `3.70` broken — 1 art), `lieu_thinh_kim` (`w25`, `3.80` broken — 1 art at Kết Đan), **`luc_ke_dien`** (`w30`, `4.50` — `Opened Granary` fires **once per fight**, leaving pure `gourd-spout`!). *(Plus `lang_hong_tieu` 0-art Main T3 Canon & `tu_binh_quyen` 2-art Kết Đan.)*
- **Unscoped Dead Healing Trees (`>= 10% healing_pct` with `0` Healing Arts — `12` builds total!):** Added **`phuong_lo_hoa`** (`w33`, `3.20` broken, `+16%`), **`mong_thuy_huong`** (`w34`, `+20.8%`), **`do_suong_nhi`**, **`kim_tich_phuc`** (`+12%`), **`nham_do_han`**, joining `lu_tan_ha` (`2.80`), `sai_thanh_phong` (`+29%`), plus zero-curse/zero-spender/zero-offense trees (`doi_huyen_nghien`, `nhiem_thanh_lam`, `cu_dong_moc`, `diem_hai_tao`, `vien_chuoc`, **`on_song_ngoc`** `3.00` 0-matched/5 non-combat, **`khuong_lac_huyen`** `w33` 6 passive/dead notables). **Rules: `LINT-B05`, `LINT-B06`, `LINT-B19`, `LINT-B22`, `LINT-B23`.**

### `BUG-P0-05` — Root-Locked & Off-Root Thunder Arts (`loi < 40`) · **12 Builds** (`+0`)
- Unchanged `12` builds (`hua_thanh_diem`, `lu_tan_ha`, `kieu_man_lau`, `chu_tri_am`, `tuong_lau_thanh`, `co_da_lan`, `tham_tich_vu`, `phuong_doan_vu`, `nhiep_vo_thanh`, `quan_vu_thanh`, `manh_da_vu`, `ung_thinh_thien`). **Rule: `LINT-B07`.**

### `BUG-P0-06` — Missing Spirit Beasts & Orphaned Companion Passives · **31 Builds** (`+4` in `w27–w34`)
- **Final Pass Additions (`+4`):** **`giai_van_tieu`** (`w32`, **`3.30` broken** — "Master of the post birds": 4/4 tree notables + `Beast-bonded` 100% dead with `owned_beasts=[]`, yet `scoped_mods_dead=0`!), `khuat_liep_nguyen` (`w27`), `tong_phi_thu`, `du_bon_van` — bringing total to **`31`** across `8+` `Beast-bonded` tamers, `14+` Phoenix bird passives, `2` Staff-and-Bow companion passives, and `5+` companion-mod trees (`khau_thanh_thao`, `diep_to_quyen`, `me_phu_van`, `doi_kim_truc`). **Rules: `LINT-B08`, `LINT-B23`.**

### `BUG-P0-07` — Balance & Progression Outliers · **68 Builds** (`+20` in `w27–w34`)
- **Final Pass Bombshell — `w27–w28` `11`-Build `Verdant Cycle` Base-Gear Trúc Cơ Surge:** `khuat_liep_nguyen` (`2.45x`, `99.9%`), `thu_phieu_binh` (`2.37x`, `99.5%`), `xa_trong_son` (`2.15x`, `99.1%`), `su_truong_ngam` (`2.02x`, `97.9%`), `dau_tien_xuan` (`1.88x`), `tuyen_bich_ha` (`1.86x`), `khang_tay_kim` (`1.84x`), `quan_tuyet_tung` (`1.83x`), `trinh_uc_van` (`1.81x`), `luong_tac_bang` (`1.68x`), `nhieu_tu_uyen` (`1.60x`) — joining `w20` `bao_nham_tinh` (`2.55x` #1 Trúc Cơ) & 9 other `Verdant Cycle` Trúc Cơ juggernauts! Plus `w28` `luong_thu_hang` (`1.98x`), `luc_dao_hoa` (`1.92x`), `cung_mac_suong` (`1.77x`), `ho_truong_pham` (`1.76x`), `quan_anh_ho` (`1.73x`), `trang_hoi_y` (`1.72x`), and `w34` `bao_thinh_trieu` (`97.7%` Luyện Khí on Tier-2 `still-moon-tide-scripture`!).
- **All 5 Confirmed Systemic Inflation Levers:** (1) `Verdant Cycle` cantrip-sprout Chaos scaling in Trúc Cơ (`21+` builds `>1.60x`); (2) `Ageless Pine` raw stat-sticking (`18` builds; `10` w/ 0 Wood buffs vs honest `duong_hao_vu`/`luc_thuong_lam`); (3) Uncapped `Pine Wave` heal-proc (`dich_kinh_lam` `1.61x` s0 base gear); (4) Multi-beast linear `power_share` (`ta_thanh_loan` `1.55x`); (5) `LK` Tier-2 sustain walls (`han_truy_phong` `99.4%`, `sam_man_dang` `99.2%`, `do_thanh_tieu` `98.1%`, `bao_thinh_trieu` `97.7%`) & `Thiên Phú` stat inflation. **Rule: `LINT-B09` + `SYS-A06`.**

### `BUG-P0-08` — Impossible Clock Arithmetic, Counter/Pan/Serve-a-Term/Sequence Resets & CD > Decay · **36 Builds** (`+7` in `w27–w34`)
- **Final Pass Additions (`+7`):**
  - **`the-handle-points-east` Non-Metal Wipes (`12 → 15` builds!):** Added **`loc_bat_quy`** (`w32`, `4.80`, 2s `flying-sword-strike`), **`mac_kinh_trap`** (`w27`, `5.10`, 2s `flying-sword-strike` + 0 Temper/Sundered), **`lang_mac_khanh`**.
  - **NEW — Pan-Emptying Weapon Breaking `Counterweight Palm` (`1`):** **`doan_moc_thinh`** (`w33`, `4.50`, `12.0%` Elo — generic 2.5s `Fan Gust` empties her Earth/Metal pans every rotation!).
  - **NEW — Fast Base Sword Breaking `Serve a Term`'s "Landed No Art Hit" (`2`):** **`au_duong_kien`** (`w31`, `4.40`) & **`khuc_liet_duong`** (`w30`, `5.40`) — 2.0s `flying-sword-strike` actively breaks `Serve a Term`!
  - **NEW — Base Sword Breaking `Bar the Gate` Composed (`1`):** **`huong_thiet_lan`** (`w33`, `4.00`, 2.0s `flying-sword-strike`).
- **Carried Over (`29`):** `van_nhan_huong` (`6.24s > 6.0s` impossible 3-cast `Read Aloud`!), `lieu_thinh_kim` (`4.5s > 3.0s` `Sundered`), `tu_binh_quyen` (`5s` Metal buff w/ 0 2nd Metal art), `a-branch-in-spring` `5s > 4s` (`5`), `remnant-next-movement` `[song]` resets (`4`, `lo_van_khanh` `3.80`), `plant-the-stele` `1.5^N` OOM (`6`), `the-pot-is-finished` `6s vs 8s` (`3`). **Rules: `LINT-B17`, `LINT-B21`, `LINT-B24`.**

---

## 4. P1 — Systemic Architecture Leaks, Telemetry Blind Spots & AI Cannibalization (`n = 502`)

- **`BUG-P1-01` — Systemic Dead Scoped Mods (`192/502` = `38.2%`, `343` Instances):**
  - **Top 12 Systemic Offenders:** `emerald-haze-canon ['moc','buff']` (**`18x`**), `pine-wave-true-canon ['moc','buff']` (**`16x`**), `hundred-blades-canon ['curse']` (**`9x`**), `tree:3327 ['tho','slow']` (**`7x`**), `tree:715 ['tho']` (**`7x`**), `tree:6085 ['moc']` (**`6x`**), `tree:6133 ['moc']` (**`6x`**), `tree:2767 ['sword','hoa']` (**`6x`**: `hang_luu_hoa`, `te_vong_quy`, `hang_minh_sa`, `do_xich_linh`, `khuc_liet_duong`...), `drawn-out-edge ['slow']` (**`6x`**), `wild-geese-formation ['tho']` (**`5x`**), `rain-chain-sword-scripture ['loi']` (**`5x`**), `true-gold-canon ['kim','debuff']` (**`4x`+`4x`**), Bow notables `tree:4207/4214 ['kim']` (**`3x`+`3x`+`3x`**: `hua_van_cung`, `ngac_hai_tieu`, **`sam_van_nuong`**!).
  - **Hall-of-Fame Dead-Mod Graveyards:** `nhieu_ha_loi` (`9/11`), `lang_hong_tieu` (`9`), `tieu_lac_anh` (`8`), **`sam_van_nuong`** (`7/9`!), `diem_hai_tao` (`6`), `hinh_lac_nhan` (`6`), `ta_quy_yen` (`5/7`), **`on_tich_nhai`** (`0` matched/`5` dead!), `uc_diep_thanh` (`5`), `tuong_bach_luyen` (`5`), `co_ky_am` (`4`), `me_thanh_dai` (`3`). **Rule: `LINT-B10`.**
- **`BUG-P1-02` (`16` dormant Keystones) & `BUG-P1-03` (`10` NPC pill-dependent builds):** Unchanged in `w27–w34`. **Rules: `LINT-B03`, `LINT-B11`.**
- **`BUG-P1-04` — Stance/AI Cannibalization, `1.0s coin-shot` & `c_art=0` False-Clean (`52` builds, `+10` in `w27–w34`):**
  - Added **`giang_vong_pham`** (`w30`, 8-art bloat starving `Strata Hammer`), **`nhiep_co_dang`** (`w32`, `+12%` Earth atk matching `c_art=0` + missing `Iron Hide Stance` + generic `phi_kiem`), **`doi_liet_cuong`** (`w33`, `Cool Ash` burn-resist blocking own `Into the Vent` self-Burn + `Kiln Mouth` hitting 0-dmg heal + `Mountain Cleave` axe), **`on_song_ngoc`** (`w34`, `3.00`, 1s `coin-shot` wasting `Assay` guaranteed crit on 0 crit multi; `11` total `coin-shot` builds incl. `quan_than_ngon`, `tang_bach_thong`, `lam_tuyet_dieu`), **`tang_mong_kien`** & **`ngu_mong_te`** (un-tagged `[curse]`/`[hoa, debuff]` leaks + `Callous` penalizing own heal). **Rules: `LINT-B12`, `LINT-B21`, `LINT-B23`, `LINT-B24`.**
- **`BUG-P1-05` — Empty Notable & Effect-Less / Pure-Penalty Relics (`30` builds):** `1` empty notable (`7790` `manh_luu_ly`), **`27`** standalone effectless named relics (`+3` in `w27–w34`: `cu_van_ly`, `sam_van_nuong`, `ta_quy_yen`), `1` combat-empty `tx-touchstone`, `1` pure-penalty `-6% HP` lamp (`mat_thu_ninh`). **Rules: `LINT-B13`, `LINT-B24`.**
- **`BUG-P1-06` — Zero Compiled Wards / Reserves Wasting Stats (`55` builds):** `39` zero-ward (`+6`: `tong_bich_linh`, `luong_thu_hang`, `mieu_thach_lan`, `phong_kinh_sa`, `on_the_hoanh`, `tang_bach_thong`) + `16` zero-reserve (`+3`: `le_bach_diem`, `kha_toan_chau`, `mat_thu_ninh`). **Rule: `LINT-B14`.**
- **`BUG-P1-07` — Weapon-Base Homographs (`7` builds):** `5` `mao` ship-anchor lancers + `2+` needle-bow/staff stand-ins (`hua_van_cung`, `sam_van_nuong`). **Rule: `LINT-B20`.**
- **`BUG-P1-08` — NEW: Locked-Payoff Orphaned Stacks, Bio Exclusions & Rigid Root-Locks (`7` builds):**
  - **Orphaned Buildup Stacks w/ Payoff Locked Above Canon Layer (`3`):** `nham_do_han` (`w32`) & `phuong_lo_hoa` (`w33`, `3.20` broken) build `Catch` while `Landing the Fish` is locked; `tang_mong_kien` (`w33`) misses `Burning Thread` leaving Knot Fire-bonus orphaned!
  - **Biographical Root-Exclusion Contradiction (`1`):** `huong_thiet_lan` (`w33`, `4.00`) — bio explicitly says *"a Metal root with no Ice"* yet takes `Frost Seed` (`[bang]`)!
  - **Rigid `CongPhap.usable()` Lockout (`1`):** `quan_than_ngon` (`w34`) — `build_note` admits `CongPhap.usable()` locked a fragile `can_cot:40` Quản clerk out of his own family's `Golden Valley Ledger Canon` onto a tanky `Mountain Heart Canon` stand-in! **Rule: `LINT-B25`.**

---

## 5. P2 — Cast Diversity, Template Cloning & Progression Calibration (`n = 502`)

- **`BUG-P2-01` — Same-Sect Clone Templates (`45` exact multi-build clusters covering **`165 / 502` builds — `32.9%` of the entire handcrafted cast!**):** Led by 7-build `Red Sun` (`nguy_dan_chu`..`mao_khai_dan`), 6-build `Verdant Cycle` #1 (`luc_thuong_lam`..`trinh_uc_van`), 6-build `Thiên Xu Pivot` (`han_hai_binh`..`tan_dinh_hanh`), 6-build `Lạc Hà Evening-Song` (`lo_xuong_van`..`hinh_lac_nhan`), 5-build `Verdant Cycle` #2 (`dam_thanh_giang`..`sam_dao_huong`), 5-build `Lạc Hà Geese`, 5-build `Phượng Minh`, 5-build `Thiên Xu Seals`, 5-build `Dipper Seals`, 4-build `Winter Toll` (`cung_mac_suong`..`lam_tuyet_dieu`). **Rule: `LINT-B15`.**
- **`BUG-P2-02` — Flagship Generic Base Gear Drought (`23` Flagships):** `22` Heroines + `1` Nguyên Anh (`la_trung_tin`). **Rule: `LINT-B16`.**
- **`BUG-P2-03` — Non-Combat Overload & Floor Collapse (`60+` builds `<25%` Elo):** Final pass adds `on_song_ngoc` (`5.5%`), `on_tich_nhai` (`7.8%`), `doan_moc_thinh` (`12.0%`), `tieu_thu_tuyen` (`17.2%`), `phuong_lo_hoa` (`18.3%`), `ngu_mong_te` (`18.6%`), `sam_van_nuong` (`18.9%`), `trinh_thu_linh` (`21.0%`), `khuong_lac_huyen` (`21.3%`), `gia_chi_lo` (`22.2%`), `uc_da_diep` (`23.6%`), `doi_liet_cuong` (`24.9%`). **Rule: `LINT-B16`.**

---

## 6. Final Master CI Linter Blueprint (`tools/design/world/lint_compiled_builds.py` — `25` Rules)

Ready for direct implementation in CI (runs over `all_packets_data.json` + `assets/data/*.json`) and for gating the redesigned build-scoring rubric at the Roundtable:

| Rule ID | Gate | Exact Deterministic Predicate | Bug Classes Killed |
|---|:---:|---|---|
| `LINT-B01` | `ERROR` | `diagnostics.only_tag_stripped_count > 0` | `BUG-P0-01` |
| `LINT-B02` | `ERROR` | Keystone `closes_stats` / `incompatible_keystones` intersects compiled stats (`Keen Edge` w/ block, `Layered Earth` w/ evade, `Open Sky` w/ full gear, `Hidden Moon` w/ HP-cost) | `BUG-P0-02` |
| `LINT-B03` | `ERROR` | Keystone prerequisite producer count == `0` (`Ageless Pine` -> Wood buff, `Fire Feeds Fire` -> Burn, `Water Begets` -> Water buff, `Heaven's Eye` -> `Exposed`, `Rising Tide` -> Water stacks) | `BUG-P0-02`, `BUG-P0-07`, `BUG-P1-02` |
| `LINT-B04` | `ERROR` | Active item/set/tech effect references missing `art_id` OR requires art tag (`needle`, `fan`, `sword`, `seal`, `escape`, `pole`, `sail`, `curse`, `field`, `flag`, `heavy_water`) with `0` matching arts | `BUG-P0-03` |
| `LINT-B05` | `ERROR` | `len(techniques.main.unlocked_arts) == 0` | `BUG-P0-04` |
| `LINT-B06` | `ERROR` | Damaging-art echo (`cloud-in-the-pool`, etc.) present while `count(a.c_art > 0) == 0` | `BUG-P0-04` |
| `LINT-B07` | `ERROR` | Variant-gated art (`loi`, `bang`, etc.) unlocked while `root.variants.get(el, 0) < art.min_root` | `BUG-P0-05` |
| `LINT-B08` | `ERROR` | (`Beast-bonded` OR `companion_*` mod OR companion effect) AND `len(owned_beasts) == 0` AND `summon_art_count == 0` | `BUG-P0-06` |
| `LINT-B09` | `WARN` | `elo_vs_median > 1.35` on non-Sect-Head/Stage 0 (`> 1.80` on Trúc Cơ), OR `sum(thien_phu) > realm_cap` without `prodigy_override` | `BUG-P0-07` |
| `LINT-B10` | `ERROR` | `scoped_mods_dead >= 2` (or `>= 1` at `BL >= 7`), OR technique passive scopes a tag absent from its own unlocked arts | `BUG-P1-01` |
| `LINT-B11` | `ERROR` | `pill-smoke` or `Alchemist's Heart` present while `len(combat_pills) == 0` | `BUG-P1-03` |
| `LINT-B12` | `WARN` | `>= 2` non-coexisting `[stance]` arts, `rooted-form` + `thorn-rain`, `Iron Hide` + suppressed finisher, `Composed` + `<=2.5s` spam/`[movement]`, `Frost Seal` + full wipe, `bind-the-flame` Wall + `The Lamp Flares` | `BUG-P1-04` |
| `LINT-B13` | `ERROR` | Notable has `mods == [] and effect is None`, OR standalone named item (`unique and not in_set`) has `0` effects/arts/wards/reserves | `BUG-P1-05` |
| `LINT-B14` | `WARN` | `reserve_eff_pct > 0` w/ `len(reserve_arts) == 0`, OR `ward_bill_pct`/`cast_ward_duration`/drain-ward bonus w/ `len(wards) == 0` | `BUG-P1-06` |
| `LINT-B15` | `WARN` | `>= 3` Tier A/B NPCs in same sect share `Jaccard(non_rolled_arts) >= 0.85` w/ `0` unique mechanics, OR `2` Heroines share `>= 0.80` | `BUG-P2-01` |
| `LINT-B16` | `WARN` | (`heroine == True` OR `realm in ("nguyen_anh", "hoa_than")`) w/ `0` named items, OR `>= 4` pure non-combat notables on `Stage 2`/`Tier A` w/ `realm_elo_pct < 0.25` | `BUG-P2-02`, `BUG-P2-03` |
| `LINT-B17` | `ERROR` | Cross-art reset interference (`[song]` vs `remnant-next-movement`; non-Metal vs `the-handle-points-east`), `Boundless Sea` on `>= 5`-spender bar w/ `< 2` Qi-restore engines, or `plant-the-stele` w/o Stele cap | `BUG-P0-02`, `BUG-P0-08` |
| `LINT-B18` | `ERROR` | Named item `holder` matches a different living `cast_id` (`holder_matches == False` cross-NPC leak: `hua_thanh_diem`, `phong_bach_ke`, `nham_do_han`) | `BUG-P0-03` |
| `LINT-B19` | `ERROR` | Damage-channel or unscoped tree-domain disjointness (`add-a-voice` on pure-Soul; `healing_pct >= 10%` on 0-heal; `curse_effect_pct`/`status_duration_pct` on 0-curse/0-status; `x_soul > 0` on 0-Soul; `>= 4` mana-pool notables w/ 0 spender) | `BUG-P0-03`, `BUG-P0-04` |
| `LINT-B20` | `ERROR` | Weapon-base semantic mismatch (`base:mao` ship anchor on spear/lance/cavalry/steppe; `base:cham` needle on bow archer) | `BUG-P1-07` |
| `LINT-B21` | `ERROR` | Clock-reachability & `1.0s` weapon guard: `min_time_to_N_casts(tag, effective_cds) > trigger_window_s` (`van_nhan_huong`, `lieu_thinh_kim`, `tu_binh_quyen`, `tien_kho_dang`); warn on `1.0s` `coin-shot` on non-Coin/empower-snipe bars | `BUG-P0-08`, `BUG-P1-04` |
| `LINT-B22` | `ERROR` | **NEW — Zero-Offense & Single-Use Floor:** Fail if `sum(c_art) == 0 and sum(soul_pct) == 0` (`gia_chi_lo`); fail if `len(active_arts) <= 1` at `Trúc Cơ+` (`kim_tich_phuc`, `lieu_thinh_kim`, `ho_tieu_dam`); fail if sole core art is `once_per_fight` (`luc_ke_dien`) | `BUG-P0-04` |
| `LINT-B23` | `ERROR` | **NEW — False-Clean Telemetry Audit:** Fail if `attack_pct[el]` matches ONLY `c_art == 0` arts (`nhiep_co_dang`, `doi_liet_cuong`); fail if `scoped_mods_matched == 0 and scoped_mods_dead >= 2` (`on_tich_nhai`, `on_song_ngoc`); count `companion_*` w/ 0 beasts (`giai_van_tieu`) as dead mods | `BUG-P0-04`, `BUG-P0-06`, `BUG-P1-01`, `BUG-P1-04` |
| `LINT-B24` | `ERROR` | **NEW — Alternation/No-Hit Disruption, Self-Burn Resist & Pure-Penalty Relics:** Flag fast base weapons breaking `Serve a Term` (`au_duong_kien`, `khuc_liet_duong`), `Counterweight Palm` pans (`doan_moc_thinh`), or `Bar the Gate` (`huong_thiet_lan`); fail pure-penalty unique items w/ 0 upside (`mat_thu_ninh`); warn if self-debuff (`Into the Vent`) is resisted by own `status_resist_pct` (`doi_liet_cuong`) | `BUG-P0-03`, `BUG-P0-08`, `BUG-P1-04`, `BUG-P1-05` |
| `LINT-B25` | `WARN` | **NEW — Locked-Payoff Stack, Bio-Exclusion & Root-Lock Audit:** Flag buildup stacks whose payoff art unlocks at `layer > current_layer` (`nham_do_han`, `phuong_lo_hoa`, `tang_mong_kien`); flag notable element contradicting explicit bio exclusion (`huong_thiet_lan` "no Ice"); flag family-canon lockouts needing `adapted_copy` (`quan_than_ngon`) | `BUG-P1-08` |
