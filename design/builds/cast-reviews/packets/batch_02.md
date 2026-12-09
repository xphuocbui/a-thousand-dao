# Pilot 50 Ground-Truth Build Review Packets — `batch_02` (Builds #26–#50)

Self-contained ground-truth build dossiers compiled directly from `assets/data/*.json` + Pass 2 engine diagnostics.
Every combat art rule, item/set/tree effect, keystone downside (`closes`), `only_tag` strip flag, and dead scoped mod is verbatim from engine data.

## Cross-Batch Scoring & Calibration Reference
- **Score Scale:** `1.0` to `10.0` in `0.5` steps. Use the full range honestly — do NOT compress all scores into 7.5–9.0.
- **Verdict Enum:** `masterpiece` (~9.0–10.0) | `strong` (~7.5–8.5) | `solid` (~6.0–7.0) | `flawed` (~4.0–5.5) | `broken` (~1.0–3.5).
- **Cross-Tier Calibration Anchors (shared across `batch_01` and `batch_02`):**
  - `mac_quy_khu` (Mạc Quy Khư, `batch_01`, `apex_lv9`, BL9, Elo 113201 / 100% realm, coh 100%, stripped=0, mimic=`apex`): Apex Lv 9 benchmark (strong cohesive multi-layer engine, 100% coherence, top Elo)
  - `doan_thanh_lang` (Đoàn Thanh Lãng, `batch_01`, `mastercraft_lv8`, BL8, Elo 46389 / 93% realm, coh 100%, stripped=0, mimic=`high`): Mastercraft Lv 8 benchmark (high-coherence proven mastercraft build)
  - `to_cam_loan` (Tô Cẩm Loan, `batch_02`, `flagship_heroine`, BL7, Elo 34132 / 43% realm, coh 100%, stripped=0, mimic=`solid`): Flagship Heroine benchmark (mid-realm BL7 heroine with high narrative depth)
  - `to_duong_chi` (Tô Dưỡng Chi, `batch_02`, `flagged_trap`, BL7, Elo 55022 / 28% realm, coh 85%, stripped=8, mimic=`trap`): Flagged Trap benchmark — only_tag cannibalization (8 arts stripped by Ten Thousand Swords)
  - `lang_hong_tieu` (Lăng Hồng Tiêu, `batch_02`, `flagged_trap`, BL5, Elo 56201 / 35% realm, coh 31%, stripped=0, mimic=`trap`): Flagged Trap benchmark — severe dead-mod anti-synergy (30.8% coherence)

## Index (25 Builds in `batch_02`)
| # | ID | Name | Group | Realm | BL | CL | Elo (Realm%) | Coh | Strip | Mimic |
|---:|---|---|---|---|---:|---:|---|---:|---:|---|
| 26 | `luc_thanh_sam` | Lục Thanh Sam | `mastercraft_lv8` | `ket_dan` | 8 | 7 | 64451 (100%) | 100% | 0 | `high` |
| 27 | `ninh_truc_thuc` | Ninh Trúc Thực | `mastercraft_lv8` | `ket_dan` | 8 | 7 | 45890 (92%) | 100% | 0 | `high` |
| 28 | `gia_hoi_xuan` | Giả Hồi Xuân | `mastercraft_lv8` | `ket_dan` | 8 | 8 | 44192 (89%) | 100% | 0 | `high` |
| 29 | `so_ngoc_ho` | Sở Ngọc Hồ | `mastercraft_lv8` | `nguyen_anh` | 8 | 9 | 58461 (65%) | 100% | 0 | `high` |
| 30 | `dong_hong_lo` | Đồng Hồng Lô | `mastercraft_lv8` | `ket_dan` | 8 | 7 | 36033 (57%) | 100% | 0 | `high` |
| 31 | `doan_ngoc_hanh` | Doãn Ngọc Hành | `mastercraft_lv8` | `nguyen_anh` | 8 | 8 | 57682 (55%) | 100% | 0 | `high` |
| 32 | `diem_tu_to` | Diêm Tử Tô | `mastercraft_lv8` | `ket_dan` | 8 | 6 | 35253 (48%) | 100% | 0 | `high` |
| 33 | `nhiep_co_tan` | Nhiếp Cô Tân | `mastercraft_lv8` | `nguyen_anh` | 8 | 8 | 73899 (95%) | 93% | 0 | `high` |
| 34 | `du_tinh_luu` | Dụ Tĩnh Lưu | `mastercraft_lv8` | `nguyen_anh` | 8 | 7 | 62783 (75%) | 90% | 0 | `high` |
| 35 | `to_van_chieu` | Tô Vãn Chiếu | `mastercraft_lv8` | `nguyen_anh` | 8 | 8 | 57664 (52%) | 81% | 0 | `high` |
| 36 | `tham_trung_binh` | Thẩm Trọng Bình | `mastercraft_lv8` | `nguyen_anh` | 8 | 6 | 55818 (32%) | 100% | 0 | `high` |
| 37 | `uy_thuong_dien` | Úy Thương Điền | `mastercraft_lv8` | `ket_dan` | 8 | 5 | 38044 (67%) | 90% | 0 | `high` |
| 38 | `on_trong_luong` | Ôn Trọng Lương | `mastercraft_lv8` | `ket_dan` | 8 | 7 | 52337 (99%) | 83% | 0 | `high` |
| 39 | `tham_chieu_anh` | Thẩm Chiếu Ảnh | `flagship_heroine` | `truc_co` | 6 | 9 | 8730 (25%) | 100% | 0 | `partial` |
| 40 | `to_cam_loan` | Tô Cẩm Loan | `flagship_heroine` | `ket_dan` | 7 | 9 | 34132 (43%) | 100% | 0 | `solid` |
| 41 | `ve_tinh_han` | Vệ Tinh Hàn | `flagship_heroine` | `nguyen_anh` | 7 | 8 | 42835 (2%) | 93% | 0 | `trap` |
| 42 | `bach_ngung_lo` | Bạch Ngưng Lộ | `flagship_heroine` | `luyen_khi` | 6 | 9 | 1214 (95%) | 100% | 0 | `partial` |
| 43 | `trieu_xich_ha` | Triệu Xích Hà | `flagship_heroine` | `luyen_khi` | 6 | 8 | -418 (91%) | 100% | 0 | `partial` |
| 44 | `ta_thanh_loan` | Tạ Thanh Loan | `flagship_heroine` | `truc_co` | 6 | 6 | 19810 (84%) | 100% | 0 | `partial` |
| 45 | `to_duong_chi` | Tô Dưỡng Chi | `flagged_trap` | `nguyen_anh` | 7 | 5 | 55022 (28%) | 85% | 8 | `trap` |
| 46 | `co_da_lan` | Cố Dạ Lan | `flagged_trap` | `nguyen_anh` | 7 | 8 | 57093 (40%) | 92% | 6 | `trap` |
| 47 | `ngu_tran_bac` | Ngũ Trấn Bắc | `flagged_trap` | `nguyen_anh` | 7 | 8 | 52659 (15%) | 96% | 0 | `trap` |
| 48 | `tram_tich_duong` | Trầm Tịch Dương | `flagged_trap` | `nguyen_anh` | 6 | 7 | 63871 (80%) | 70% | 0 | `partial` |
| 49 | `lang_hong_tieu` | Lăng Hồng Tiêu | `flagged_trap` | `nguyen_anh` | 5 | 7 | 56201 (35%) | 31% | 0 | `trap` |
| 50 | `tieu_lac_anh` | Tiêu Lạc Anh | `flagged_trap` | `ket_dan` | 5 | 8 | 36218 (58%) | 50% | 0 | `trap` |

---

## #26 — Lục Thanh Sam (陸青杉) [`luc_thanh_sam`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 2) · Age 350y · Sex `M` · Tier `A` · CL `7` / BL `8`
- **Name Gloss:** The green fir
- **Sect / Rank / Role:** Hộ Lâm Đường (chinh/minor; Hall of the Forest Wardens) | Rank: tong_chu | Role: Founder and head of Hộ Lâm Đường (910): forest wardens; spirit wood for Thúy Vi's furnaces
- **Wants:** To see the Forest of First Light put up a spirit seedling again before he dies, and to hand the hall on still sending the wood.
- **Secret:** In 1150 Úy Thanh Diễm needed a great spirit tree for the night of his breakthrough over the Green Furnace. Lục sat the night of asking beside the Grandmother Fir of Sơ Hiểu Lâm, and the tree gave no answer. He felled it at dawn anyway and told the hall it had said yes. No spirit seedling has come up in that forest since. The only other person who sat that night is Mi Túc Thụ.
- **Authored Build Thesis (`build_note`):** Rooted, slow and hard to kill: one stroke of the axe, then the forest closes round him.
- **Traits:** `personality`: Loyal: mission_income_pct +3.4; escape_pct -2.4; Patient: cultivation_speed_pct +1; travel_speed_pct -8; Honest: tam_ma_resist_pct +1.6; stealth -1.6 | `calling`: Herbalist: herb_growth_pct +1.3; travel_speed_pct -4 | `gained`: Sworn sibling: healing_pct +2.4; mission_income_pct -1.7; trigger: sworn_oath | `upbringing`: Merchant's child: Raised behind a counter; counts in their sleep. (mission_income_pct +8) | `talent`: Sturdy (T1): Bone and body (căn cốt) gift. (can_cot +6); Unshaken (T2): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +12; tam_ma_resist_pct +6) | `lifestyle`: Gardener: Tends spirit herbs with love; talks to them. (herb_growth_pct +8) | `health`: Old wound: A wound that never closed properly; aches before rain. (khi_huyet_pct -4)

### 2. Stats & Foundation
- **Archetype:** `linh_thuc_su` · **Root Elements:** moc:68, thuy:42, tho:30 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:60, can_cot:70, than_hon:62, khi_van:50, dao_tam:74, mi_luc:52
- **Skills:** linh_thuc:8, dan_dao:2

### 3. Techniques & Unlocked Combat Arts
- **MAIN `verdant-cycle-scripture`** — Verdant Cycle Scripture (Thanh Hoàn Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: khi_huyet_pct +12; stack_effect_pct +8 [moc]; stack_duration_pct +10 [moc]; healing_pct +6; art_cost_pct -6; health_regen_inc_pct +8; art_speed_pct +4 [moc] | Unlocks: `seed-of-spring, rooted-form, second-spring, harvest-bloom`
- **AUX_1 `night-beside-the-tree`** — Night Beside the Tree (Túc Thụ Quyết) (Tier 1, Layer 9/9) | Passives/Bonuses: khi_huyet_pct +10; accuracy_pct +6; health_regen_inc_pct +8; healing_pct +6; stack_effect_pct +8 [moc, debuff] | Unlocks: `second-spring, the-forest-listens, bark-closes`
- **Unlocked Combat Arts (6 total):**
  - `seed-of-spring` (Seed of Spring (Xuân Chủng), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,seed,quick] cd=5s cost=0.04 c_art=1.1 | Mechs: buff=4stk/8s; empower(2); counters=[seed]; triggers=[hit_landed,hit_landed]
    - *Rule:* Hits and gives you 4 Wood stacks for 8 s; each landing banks a Seed (up to 3), and your next art fired, whatever it is, sprouts every banked Seed into 4 more Wood stacks on you, 3 Poison on the foe and a 1.5 % heal. Fired with 4 Seeds (spent; every Wood art you land plants one) and 8 Wood stacks on you, the hit lands 3.5 times as hard; or with 8 Poison stacks on the foe (eaten, every 4 also a Chaos hit) it lands 2.5 times as hard.
  - `rooted-form` (Rooted Form (Cắm Rễ Thế), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,buff,stance,form] cd=6s cost=0.03 c_art=0 | Mechs: states=[rooted]; counters=[seed]; triggers=[art_fired,pulse,pulse]
    - *Rule:* Toggles Rooted Form: health regeneration, healing and damage reduction up, arts 20 % slower, and Thorn Rain is suppressed. Each pulse in the form puts 2 Poison stacks on the foe and plants a Seed, plus 2 more Poison for every 10 Wood stacks you hold.
  - `second-spring` (Second Spring (Tái Xuân), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,heal,spring] cd=8s cost=0.05 c_art=0 c_heal=2.5 | Mechs: steps(2); counters=[spring,seed]; guards(1); triggers=[heal_restored,heal_restored]
    - *Rule:* Heals you when you are at 95 % health or less. Every heal from a healing art counts a Spring, and at 3 Springs your last art fires again at 40 % (once more per further 3), resetting the count. Fired with 6 Wood stacks, 2 Seeds or in Rooted Form it heals more and strikes; the firing after that, with 3 Springs or you at 40 % health or less, heals hugely, strikes for a great hit and fires your last art again in full.
  - `harvest-bloom` (Harvest Bloom (Thu Hoạch Khai Hoa), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,poison,bloom,heavy] cd=6s cost=0.05 c_art=1.6 | Mechs: debuff=2stk/8s; empower(3); counters=[seed]; triggers=[empowered]
    - *Rule:* A heavy Wood hit that lays 2 Poison stacks for 8 s. With 12 Poison stacks on the foe it harvests them, every 2 blooming as a Chaos hit and a heal; or it spends 4 Seeds, or 10 of your own Wood stacks (every 5 blooming as a Chaos hit). Any harvest hits four times as hard and ripples once more.
  - `the-forest-listens` (The Forest Listens (Lâm Thính), from `tech:night-beside-the-tree`) — `elem/wood` tags=[wood,seal] cd=8s cost=0.03 c_art=0 | Mechs: counters=[forest_listens_sec,forest_listens_sure,forest_listens_pulse]; triggers=[art_fired,art_fired,was_hit,evaded,was_evaded,pulse,pulse,pulse,pulse]
    - *Rule:* For 6 s your next damaging art against the foe cannot miss (+500 accuracy), and each second the foe pressed while it lasts it takes 1 Wood stack (8 s).
  - `bark-closes` (Bark Closes (Bì Hợp), from `tech:night-beside-the-tree`) — `elem/wood` tags=[wood,stance,ward] cd=8s cost=0.04 c_art=0 | Mechs: states=[bark-closes,rooted,rooted-bark]; counters=[bark_sec,seed]; triggers=[art_fired,art_fired,art_fired,art_fired,art_fired,always,pulse,pulse,pulse,pulse,pulse]
    - *Rule:* Wraps you in bark for 4 s: you take less damage (dampen_taken 25), heal 2 % of health each second, your evade is 0, and you enter a Composed bark stance (cannot be Pressing), coexisting cleanly with Rooted Form via combined stance rooted-bark.

### 4. Gear & Artifact Sets
- **Named `hlm-asking-axe`** — The Asking Axe (Vấn Thụ Phủ) (G3, base `phu`, el `moc`, fam `wood`) [unique, holder=luc_thanh_sam(MATCH)] | Mods: attack_pct +18 [moc]; pierce_pct +8; khi_huyet_pct +10; stack_effect_pct +16 [moc, debuff]
  - *Item Effect* **One Stroke**: The Asking Axe: your first Composed hit on a foe each fight deals 30 % more damage (Combat rule 25: Composed is 2 s without a damaging/movement art or evade).
- **Named `hlm-first-light-heart`** — Heart of First Light (Sơ Hiểu Tâm Mộc) (G4, base `ngoc_boi`, el `moc`, fam `wood`) [unique, holder=luc_thanh_sam(MATCH)] | Mods: healing_pct +12; health_regen_inc_pct +36; linh_luc_pct +10; status_resist_pct +10
  - *Item Effect* **The Tree Did Not Answer**: Heart of First Light: once a fight, when you would take a killing blow, the heartwood takes it instead and you are left at a tenth of your health. After that the pendant gives no healing for the rest of the fight (its +12 % healing and +36 % health_regen_inc stop).
- **Named `hlm-white-wax-robe`** — White-Wax Warden's Robe (Bạch Lạp Bào) (G3, base `dao_bao`, el `moc`, fam `wood`) [unique, holder=luc_thanh_sam(MATCH)] | Mods: khi_huyet_pct +12; health_regen_inc_pct +20; healing_taken_pct +9; defense_pct +10
- **Artifact Sets (Active & Partial):**
  - **First Light (Sơ Hiểu Tam Kiện)** (`hlm-first-light`, 3/3 — COMPLETE) | Equipped: `hlm-asking-axe, hlm-first-light-heart, hlm-white-wax-robe`
    - *Unlocked (2pc):* health_regen_inc_pct +15; khi_huyet_pct +6
    - *Unlocked (3pc):* none | Effect **The Forest Closes (Lâm Hợp)**: First Light, full set (3 pieces): after each axe stroke (Mountain Cleave) you brace for 6 s: your evade is 0, you regenerate 2 % of your health each second, and the foe that hits you gains a Wood stack (8 s).
    - *Set Story:* The axe he has felled with since 910, the Grandmother Fir's heartwood and his father's white wax: the warden's whole life, worn in the forest he keeps.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `moc` · **Targets (8):** 1 keystones, 7 notables
  - **KEYSTONE `9002` Ageless Pine (Vạn Niên Tùng)**: health_regen_pct +2.52; khi_huyet_pct +41.6 | Effect **Ageless Pine (Vạn Niên Tùng)**: Your Wood buff stacks never fall off during a fight. Closes: Fire resistance -25. | **CLOSES (Downside):** Fire resistance −25 % (`resist_pct` [fire] −25)
  - `notable 6403` **Taproot (Chủ Căn)**: health_regen_pct +0.4; khi_huyet_pct +6.6
  - `notable 6312` **Climbing Vine (Phan Đằng)**: khi_huyet_pct +6.6; health_regen_inc_pct +13.3
  - `notable 6299` **Growth Rings (Niên Luân)**: health_regen_pct +0.4; breakthrough_chance +0.8
  - `notable 5591` **Deep Roots (Thâm Căn)**: health_regen_pct +0.4; khi_huyet_pct +6.6
  - `notable 5597` **World Tree (Kiến Mộc)**: health_regen_pct +0.5; health_regen_inc_pct +10
  - `notable 6263` **Leaf Shield (Diệp Thuẫn)**: resist_pct +125 [physical]; block_rating +10
  - `notable 5379` **Rain on Bamboo (Vũ Trúc)**: health_regen_inc_pct +16.6; health_regen_pct +0.3
- **The Way:** canonical=`moc` · facet=`Rừng (the Forest)` · unlocked=`moc` · scripted=`none`
  - **Way `moc` (Mộc Đạo — Khô Vinh):** Wood — Wither and Bloom. Growing regeneration and Poison stacks, thorny retaliation, forest companions, and Blossom bursts. (theme_stats: `attack_pct, block_rating, companion_power_pct, formation_power_pct, healing_pct, healing_taken_pct, health_regen_inc_pct, health_regen_pct, herb_growth_pct, khi_huyet_pct, stack_duration_pct, stack_effect_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `64451.4` (Global Rank `#12`, Realm Pct `100.0%`, vs Realm Median `1.821x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`6` · mechanic_arts=`6` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, counters, debuff, effects, empower, guards, heal, states, steps`
- **Synergy & Coherence:** focal=`heal` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`6` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Heal · 5-layer synergy · 6 mechanic arts (8 roles) · 100% coherent · 100% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=8/7, keystones=1, aux=1]; `lv9_interactive_loop` (techniques): Deep interactive loop ((arts >=7 OR (arts >=6 & ward/reserve >=1)), combat_roles >=5, distinct_mechanics >=6) [arts=6 (wards+res=0), roles=8/5, dmech=9/6]

---

## #27 — Ninh Trúc Thực (甯竹實) [`ninh_truc_thuc`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 1) · Age 300y · Sex `M` · Tier `A` · CL `7` / BL `8`
- **Name Gloss:** The bamboo seed the phoenix eats (Trang Tử)
- **Sect / Rank / Role:** Trúc Thực Viên (chinh/minor; Garden of the Bamboo Seed) | Rank: tong_chu | Role: Head of Trúc Thực Viên since 1050; the spirit farmer who makes the bamboo seed every year
- **Wants:** To find one disciple who can carry the censer into the grove after him.
- **Secret:** He has not bred a new bamboo. It is the old sixty-year grove, forced to seed every spring by his Fire. When he stops, every clump will flower at once and die, and the rats will come as they did in 990, but worse, because they have been breeding on the yearly seed for 150 years.
- **Authored Build Thesis (`build_note`):** The bamboo breeder: the continent's best spirit farmer. He has stored the Sixty-Year Flower for 160 years and never flowered.
- **Traits:** `personality`: Diligent: mission_income_pct +3.4; healing_taken_pct -4.8; Content: tam_ma_resist_pct +1.6; cultivation_speed_pct -1; Generous: mi_luc +2.4; mission_income_pct -3.4 | `calling`: Herbalist: herb_growth_pct +1.3; travel_speed_pct -4 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Sect-raised: Taken in as a child; the sect is the only home they know. (cultivation_speed_pct +3) | `talent`: Quick-minded (T1): Comprehension (ngộ tính) gift. (ngo_tinh +6); Steady (T1): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +6) | `path`: Flawless foundation: Built every stage without a crack; slow and sure. (breakthrough_chance +3; linh_luc_pct +4) | `lifestyle`: Gardener: Tends spirit herbs with love; talks to them. (herb_growth_pct +8)

### 2. Stats & Foundation
- **Archetype:** `linh_thuc_su` · **Root Elements:** moc:80, hoa:54 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:70, can_cot:62, than_hon:58, khi_van:66, dao_tam:66, mi_luc:64
- **Skills:** linh_thuc:9, dan_dao:3

### 3. Techniques & Unlocked Combat Arts
- **MAIN `verdant-cycle-scripture`** — Verdant Cycle Scripture (Thanh Hoàn Kinh) (Tier 1, Layer 8/9) | Passives/Bonuses: khi_huyet_pct +12; stack_effect_pct +8 [moc]; stack_duration_pct +10 [moc]; healing_pct +6; art_cost_pct -6; health_regen_inc_pct +8; art_speed_pct +4 [moc] | Unlocks: `seed-of-spring, rooted-form, second-spring, harvest-bloom`
- **AUX_1 `sixty-year-flower`** — Sixty-Year Flower (Lục Thập Niên Hoa) (Tier 2, Layer 9/12) | Passives/Bonuses: khi_huyet_pct +12; lifespan_years +10; stack_effect_pct +12 [moc]; stack_duration_pct +15 [moc]; healing_pct +10; health_regen_inc_pct +15; defense_pct +6 | Unlocks: `store-the-culm, the-flowering`
- **Unlocked Combat Arts (6 total):**
  - `seed-of-spring` (Seed of Spring (Xuân Chủng), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,seed,quick] cd=5s cost=0.04 c_art=1.1 | Mechs: buff=4stk/8s; empower(2); counters=[seed]; triggers=[hit_landed,hit_landed]
    - *Rule:* Hits and gives you 4 Wood stacks for 8 s; each landing banks a Seed (up to 3), and your next art fired, whatever it is, sprouts every banked Seed into 4 more Wood stacks on you, 3 Poison on the foe and a 1.5 % heal. Fired with 4 Seeds (spent; every Wood art you land plants one) and 8 Wood stacks on you, the hit lands 3.5 times as hard; or with 8 Poison stacks on the foe (eaten, every 4 also a Chaos hit) it lands 2.5 times as hard.
  - `rooted-form` (Rooted Form (Cắm Rễ Thế), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,buff,stance,form] cd=6s cost=0.03 c_art=0 | Mechs: states=[rooted]; counters=[seed]; triggers=[art_fired,pulse,pulse]
    - *Rule:* Toggles Rooted Form: health regeneration, healing and damage reduction up, arts 20 % slower, and Thorn Rain is suppressed. Each pulse in the form puts 2 Poison stacks on the foe and plants a Seed, plus 2 more Poison for every 10 Wood stacks you hold.
  - `second-spring` (Second Spring (Tái Xuân), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,heal,spring] cd=8s cost=0.05 c_art=0 c_heal=2.5 | Mechs: steps(2); counters=[spring,seed]; guards(1); triggers=[heal_restored,heal_restored]
    - *Rule:* Heals you when you are at 95 % health or less. Every heal from a healing art counts a Spring, and at 3 Springs your last art fires again at 40 % (once more per further 3), resetting the count. Fired with 6 Wood stacks, 2 Seeds or in Rooted Form it heals more and strikes; the firing after that, with 3 Springs or you at 40 % health or less, heals hugely, strikes for a great hit and fires your last art again in full.
  - `harvest-bloom` (Harvest Bloom (Thu Hoạch Khai Hoa), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,poison,bloom,heavy] cd=6s cost=0.05 c_art=1.6 | Mechs: debuff=2stk/8s; empower(3); counters=[seed]; triggers=[empowered]
    - *Rule:* A heavy Wood hit that lays 2 Poison stacks for 8 s. With 12 Poison stacks on the foe it harvests them, every 2 blooming as a Chaos hit and a heal; or it spends 4 Seeds, or 10 of your own Wood stacks (every 5 blooming as a Chaos hit). Any harvest hits four times as hard and ripples once more.
  - `store-the-culm` (Store the Culm (Tàng Tiết), from `tech:sixty-year-flower`) — `elem/wood` tags=[wood,stance,buff] cd=4.5s cost=0.03 c_art=0 | Mechs: counters=[culm_storing,bloom,flowered]; guards(2); triggers=[art_fired,always,pulse]
    - *Rule:* Draws Wood qi inward into the culm for 6 s (tracked by culm_storing, leaving Rooted Form intact): grants 1 stored bloom layer at once, +45 resistance and 8 % damage dampening while storing, and 1 more bloom layer each pulse you have fired no Wood art in the last 1 s.
  - `the-flowering` (The Flowering (Khai Hoa), from `tech:sixty-year-flower`) — `elem/wood` tags=[wood,heal] cd=6s cost=0.02 c_art=0 | Mechs: states=[flowered]; counters=[bloom,flowered]; guards(3); triggers=[art_fired,art_fired]
    - *Rule:* Once per fight (with 2+ stored bloom layers, when you drop to 65 % health or below, the foe drops to 45 % health or below, or bloom reaches 10): releases all stored bloom. For each layer, heals 6 % of maximum health, lays 3 Wood poison stacks (10 s) on the foe, and grants 1 Wood buff stack (10 s). Then seals your Wood arts for the rest of the fight (the flowered state suppresses lineage and Wood catalogue arts).

### 4. Gear & Artifact Sets
- **Named `ttv-seed-warming-censer`** — Seed-Warming Censer (Ôn Chủng Lô) (G3, base `huong_lo`, el `hoa`, fam `fire`) [unique, holder=ninh_truc_thuc(MATCH)] | Mods: stack_effect_pct +20 [moc, buff]; linh_luc_regen_inc_pct +12; health_regen_inc_pct +20; khi_huyet_pct +8
  - *Item Effect* **Warm the Grove**: Seed-Warming Censer (1v1 rewrite of allies -> you): Wood buff stacks you lay last 25 % longer (+2 to 2.5 s on 8-10 s batches), and when you gain Wood buff stacks (once per pulse) you also gain 1 Fire buff stack for 6 s and +0.5 % max health regeneration per second for 6 s.
- **Named `ttv-flowering-bell`** — Bell of the Flowering (Khai Hoa Chung) (G3, base `chuong`, el `moc`, fam `wood`) [unique, holder=ninh_truc_thuc(MATCH)] | Mods: health_regen_inc_pct +20; defense_pct +8; soul_res_pct +15; linh_luc_regen_inc_pct +8
- **Named `ttv-seed-picker-ring`** — Seed-Picker's Ring (Thái Chủng Nhẫn) (G3, base `nhan`, el `moc`, fam `wood`) [unique, holder=ninh_truc_thuc(MATCH)] | Mods: healing_pct +10; stack_effect_pct +18 [moc, buff]; khi_huyet_pct +8; linh_luc_pct +8
- **Artifact Sets (Active & Partial):**
  - **The Yearly Seed (Niên Chủng Tam Bảo)** (`ttv-yearly-seed`, 3/3 — COMPLETE) | Equipped: `ttv-seed-warming-censer, ttv-flowering-bell, ttv-seed-picker-ring`
    - *Unlocked (2pc):* health_regen_inc_pct +12; stack_effect_pct +8 [moc, buff]
    - *Unlocked (3pc):* none | Effect **Forced to Seed (Cưỡng Kết)**: The Yearly Seed, full set (3 pieces): each Fire art you cast resets the dry clock, refreshes every Wood buff stack on you, and adds 1 Wood buff stack for 10 s. If you go 10 s without casting a Fire art while carrying Wood buff stacks, all your Wood buff stacks flower at once: each heals 3 % of maximum health, they are consumed, and the 10 s clock restarts.
    - *Set Story:* The censer, the bell that stopped ringing and the ring of the seed-picker who bore him. The head holds all three and wears them into the grove every spring. The bell is silent because he has not let the grove flower, and he hopes no one asks why.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `moc` · **Targets (6):** 1 keystones, 5 notables
  - **KEYSTONE `6496` Spirit Garden (Linh Viên)**: herb_growth_pct +33.3; field_plots +1 | Effect **Spirit Garden (Linh Viên)**: Herbs in your spirit fields ripen a season sooner. Closes: you can keep at most one spirit beast. | **CLOSES (Downside):** at most one spirit beast
  - `notable 6142` **Bamboo Grove (Trúc Lâm)**: art_speed_pct +12.5 [moc]; accuracy_pct +6
  - `notable 6117` **Seedling Field (Miêu Điền)**: breakthrough_chance +0.8; health_regen_inc_pct +13.3
  - `notable 6133` **Bamboo Joint (Trúc Tiết)**: basic_speed_pct +15; crit_chance_pct +6 [moc]
  - `notable 5706` **Spirit Seed (Linh Chủng)**: herb_growth_pct +4.4; healing_pct +8
  - `notable 5748` **Hundred Herbs Kept Alive (Bách Thảo Tàng Linh)**: herb_growth_pct +2.2
- **The Way:** canonical=`tu_thoi` · facet=`Luân Niên (the Turning Year) / Xuân (Spring)` · unlocked=`tu_thoi` · scripted=`none`
  - **Way `tu_thoi` (Tứ Thời Đạo — Xuân Hạ Thu Đông):** Four Seasons — Spring, Summer, Autumn, Winter. Calendar-driven seasonal power across Spring growth, Summer fury, Autumn harvest executes, Winter stillness, and years lived. (theme_stats: `art_speed_pct, attack_pct, crit_damage_pct, cultivation_speed_pct, defense_pct, healing_pct, health_regen_pct, herb_growth_pct, khi_huyet_pct, linh_luc_regen_pct, resist_pen_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `45889.6` (Global Rank `#59`, Realm Pct `91.9%`, vs Realm Median `1.297x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`6` · mechanic_arts=`6` · roles=`counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, counters, debuff, effects, empower, guards, heal, states, steps`
- **Synergy & Coherence:** focal=`wood` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`10` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Wood · 5-layer synergy · 6 mechanic arts (7 roles) · 100% coherent · 92% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=6/7, keystones=1, aux=1]; `lv9_interactive_loop` (techniques): Deep interactive loop ((arts >=7 OR (arts >=6 & ward/reserve >=1)), combat_roles >=5, distinct_mechanics >=6) [arts=6 (wards+res=0), roles=7/5, dmech=9/6]

---

## #28 — Giả Hồi Xuân (賈回春) [`gia_hoi_xuan`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 1) · Age 180y · Sex `F` · Tier `A` · CL `8` / BL `8`
- **Name Gloss:** Brings back the spring
- **Sect / Rank / Role:** Unaffiliated / Rogue | Rank: - | Role: Healer of Hạnh Hoa Thị, the apricot-blossom market: cures what the alchemists of three sects will not touch
- **Wants:** To leave the clinic and the tree to Nhiêu Tử Uyển (nhieu_tu_uyen), and to teach her to cure without tasting.
- **Secret:** She learns each new poison Ô Thiềm Tử sends by tasting it first. A hundred and fifty years of them sit in her meridians, held down by her own needles, and that is why her lips are blue. She has perhaps forty years left, not three hundred, and has told only the abbess. She also knows how to wake the gardener Tề Vong Quy (te_vong_quy) and has not done it: his daughter asked, and his mistress did not.
- **Authored Build Thesis (`build_note`):** The apricot-blossom healer: a second spring for whoever others gave up on. Her own needle art is proposed in market-folk.techniques.json (second-spring-needle-art).
- **Traits:** `personality`: Compassionate: healing_pct +4.8; mission_income_pct -3.4; Humble: tam_ma_resist_pct +1.6; mi_luc -2.4; Patient: cultivation_speed_pct +1; travel_speed_pct -8 | `calling`: Herbalist: herb_growth_pct +1.3; travel_speed_pct -4 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Merchant's child: Raised behind a counter; counts in their sleep. (mission_income_pct +8) | `talent`: Unshaken (T2): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +12; tam_ma_resist_pct +6) | `path`: Poison-proofed: Ate poisons for years to build a tolerance; poison is their tool too. (dan_doc_resist_pct +12; status_resist_pct +4) | `lifestyle`: Gardener: Tends spirit herbs with love; talks to them. (herb_growth_pct +8) | `health`: Lingering poison: A poison no one has cured; it flares in the cold months. (khi_huyet_pct -3; status_resist_pct -4)

### 2. Stats & Foundation
- **Archetype:** `dan_su` · **Root Elements:** moc:78, thuy:60 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:72, can_cot:60, than_hon:66, khi_van:58, dao_tam:74, mi_luc:70
- **Skills:** dan_dao:7

### 3. Techniques & Unlocked Combat Arts
- **MAIN `verdant-cycle-scripture`** — Verdant Cycle Scripture (Thanh Hoàn Kinh) (Tier 1, Layer 8/9) | Passives/Bonuses: khi_huyet_pct +12; stack_effect_pct +8 [moc]; stack_duration_pct +10 [moc]; healing_pct +6; art_cost_pct -6; health_regen_inc_pct +8; art_speed_pct +4 [moc] | Unlocks: `seed-of-spring, rooted-form, second-spring, harvest-bloom`
- **AUX_1 `second-spring-needle-art`** — Second Spring Needle Art (Hồi Xuân Châm Pháp) (Tier 1, Layer 6/9) | Passives/Bonuses: khi_huyet_pct +10; healing_pct +10; health_regen_inc_pct +12; status_resist_pct +10; stack_duration_pct +10 [moc] | Unlocks: `draw-the-poison, apricot-second-spring`
- **Unlocked Combat Arts (6 total):**
  - `seed-of-spring` (Seed of Spring (Xuân Chủng), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,seed,quick] cd=5s cost=0.04 c_art=1.1 | Mechs: buff=4stk/8s; empower(2); counters=[seed]; triggers=[hit_landed,hit_landed]
    - *Rule:* Hits and gives you 4 Wood stacks for 8 s; each landing banks a Seed (up to 3), and your next art fired, whatever it is, sprouts every banked Seed into 4 more Wood stacks on you, 3 Poison on the foe and a 1.5 % heal. Fired with 4 Seeds (spent; every Wood art you land plants one) and 8 Wood stacks on you, the hit lands 3.5 times as hard; or with 8 Poison stacks on the foe (eaten, every 4 also a Chaos hit) it lands 2.5 times as hard.
  - `rooted-form` (Rooted Form (Cắm Rễ Thế), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,buff,stance,form] cd=6s cost=0.03 c_art=0 | Mechs: states=[rooted]; counters=[seed]; triggers=[art_fired,pulse,pulse]
    - *Rule:* Toggles Rooted Form: health regeneration, healing and damage reduction up, arts 20 % slower, and Thorn Rain is suppressed. Each pulse in the form puts 2 Poison stacks on the foe and plants a Seed, plus 2 more Poison for every 10 Wood stacks you hold.
  - `second-spring` (Second Spring (Tái Xuân), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,heal,spring] cd=8s cost=0.05 c_art=0 c_heal=2.5 | Mechs: steps(2); counters=[spring,seed]; guards(1); triggers=[heal_restored,heal_restored]
    - *Rule:* Heals you when you are at 95 % health or less. Every heal from a healing art counts a Spring, and at 3 Springs your last art fires again at 40 % (once more per further 3), resetting the count. Fired with 6 Wood stacks, 2 Seeds or in Rooted Form it heals more and strikes; the firing after that, with 3 Springs or you at 40 % health or less, heals hugely, strikes for a great hit and fires your last art again in full.
  - `harvest-bloom` (Harvest Bloom (Thu Hoạch Khai Hoa), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,poison,bloom,heavy] cd=6s cost=0.05 c_art=1.6 | Mechs: debuff=2stk/8s; empower(3); counters=[seed]; triggers=[empowered]
    - *Rule:* A heavy Wood hit that lays 2 Poison stacks for 8 s. With 12 Poison stacks on the foe it harvests them, every 2 blooming as a Chaos hit and a heal; or it spends 4 Seeds, or 10 of your own Wood stacks (every 5 blooming as a Chaos hit). Any harvest hits four times as hard and ripples once more.
  - `draw-the-poison` (Draw the Poison (Bạt Độc), from `tech:second-spring-needle-art`) — `elem/wood` tags=[wood,heal,cleanse,needle] cd=5s cost=0.04 c_art=0 c_heal=1.6 | Mechs: cleanse=2; triggers=[art_fired]
    - *Rule:* Needles draw poison and stagnant qi back along the meridian: restores health (1.6 c), cleanses 2 debuff stacks, and clears 1 curse if you carry one.
  - `apricot-second-spring` (Second Spring (Hồi Xuân), from `tech:second-spring-needle-art`) — `elem/wood` tags=[wood,heal,needle] cd=7s cost=0.05 c_art=0 c_heal=2 | Mechs: buff=2stk/6s; counters=[spring_hot]; triggers=[art_fired,pulse,pulse,pulse]
    - *Rule:* A slow apricot-clinic needle cure: restores health (2.0 c) and 2 Wood buff stacks (6 s), then pulses slow healing over 5 s that grows stronger as your health falls.

### 4. Gear & Artifact Sets
- **Named `mf-second-spring-needles`** — Second Spring Needles (Hồi Xuân Châm) (G4, base `cham`, el `moc`, fam `wood`) [unique, holder=gia_hoi_xuan(MATCH)] | Mods: healing_pct +16; health_regen_inc_pct +30; status_resist_pct +12; dan_doc_resist_pct +20
  - *Item Effect* **Second Spring**: Second Spring Needles (Hồi Xuân Châm): once a fight, while you are below a quarter of your health, the next poison batch or curse placed on you lands at half strength.
- **Named `mf-apricot-gourd`** — Apricot-Wood Gourd (Hạnh Mộc Hồ) (G3, base `ho_lo`, el `moc`, fam `wood`) [unique, holder=gia_hoi_xuan(MATCH)] | Mods: healing_pct +12; dan_doc_resist_pct +10; linh_luc_regen_inc_pct +10; khi_huyet_pct +10
- **Named `mf-clinic-pendant`** — Clinic Jade (Y Quán Ngọc) (G3, base `ngoc_boi`, el `thuy`, fam `water`) [unique, holder=gia_hoi_xuan(MATCH)] | Mods: status_resist_pct +15; health_regen_inc_pct +20; soul_res_pct +10; linh_luc_pct +8
- **Artifact Sets (Active & Partial):**
  - **Apricot Clinic (Hạnh Hoa Y Cụ)** (`mf-apricot-clinic`, 3/3 — COMPLETE) | Equipped: `mf-second-spring-needles, mf-apricot-gourd, mf-clinic-pendant`
    - *Unlocked (2pc):* healing_pct +6; status_resist_pct +6
    - *Unlocked (3pc):* none | Effect **Apricot Clinic's Spring (Hạnh Quán Hồi Xuân)**: Apricot Clinic (Hạnh Hoa Y Cụ), 3 pieces: a poison or curse the Needles draw into you heals you over its duration instead of harming you, at half its strength.
    - *Set Story:* Her old master Mẫn Tế Thế's needles, and the gourd and jade she added to them. Her heir Nhiêu Tử Uyển uses the needles when she is away, and gives them back.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `moc` · **Targets (6):** 1 keystones, 5 notables
  - **KEYSTONE `9002` Ageless Pine (Vạn Niên Tùng)**: health_regen_pct +2.52; khi_huyet_pct +41.6 | Effect **Ageless Pine (Vạn Niên Tùng)**: Your Wood buff stacks never fall off during a fight. Closes: Fire resistance -25. | **CLOSES (Downside):** Fire resistance −25 % (`resist_pct` [fire] −25)
  - `notable 784` **Green Root (Thanh Căn)**: khi_van +0.8; health_regen_pct +0.4
  - `notable 6093` **Weeping Willow (Thùy Liễu)**: health_regen_inc_pct +13.3; healing_pct +8
  - `notable 6357` **Spirit Berries (Linh Quả)**: healing_pct +8; khi_huyet_pct +6.6
  - `notable 6358` **Vermilion Fruit (Chu Quả)**: healing_pct +8; health_regen_pct +0.4
  - `notable 6170` **Pine Needle Tea (Tùng Châm Trà)**: status_resist_pct +20 [poison]; health_regen_inc_pct +13.3
- **The Way:** canonical=`sinh_tu` · facet=`Sinh (Life) / Ranh Giới (the Threshold)` · unlocked=`sinh_tu` · scripted=`none`
  - **Way `sinh_tu` (Sinh Tử Đạo — Sinh Diệt):** Life and Death — Arising and Passing. Overflow healing turned into Light damage, anti-heal Withering, Down-step threshold walking, Corpse Rot, and longevity. (theme_stats: `attack_pct, crit_damage_pct, healing_pct, healing_taken_pct, health_regen_inc_pct, health_regen_pct, khi_huyet_pct, lifespan_pct, linh_luc_pct, resist_pen_pct, status_duration_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `44192.3` (Global Rank `#64`, Realm Pct `89.4%`, vs Realm Median `1.249x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`6` · mechanic_arts=`6` · roles=`counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, cleanse, counters, debuff, effects, empower, guards, heal, states, steps`
- **Synergy & Coherence:** focal=`heal` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`4` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Heal · 5-layer synergy · 6 mechanic arts (7 roles) · 100% coherent · 89% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=6/7, keystones=1, aux=1]; `lv9_interactive_loop` (techniques): Deep interactive loop ((arts >=7 OR (arts >=6 & ward/reserve >=1)), combat_roles >=5, distinct_mechanics >=6) [arts=6 (wards+res=0), roles=7/5, dmech=10/6]

---

## #29 — Sở Ngọc Hồ (楚玉壺) [`so_ngoc_ho`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 1) · Age 390y · Sex `F` · Tier `A` · CL `9` / BL `8`
- **Name Gloss:** Ngọc hồ is the jade vessel that holds the ice heart (Vương Xương Linh)
- **Sect / Rank / Role:** Băng Tâm Các (chinh/great; Pavilion of the Ice Heart) | Rank: tong_chu | Role: Head of Băng Tâm Các, Keeper of the Vessel
- **Wants:** To leave the Pavilion stronger than she found it, and to name an heir who will not need her.
- **Secret:** She knows the Jade Vessel Array is weakening and has not told the sect, because she does not know how to mend it without Tiết Hàn Mai, who is dying.
- **Authored Build Thesis (`build_note`):** The still Keeper: stands in the Heart in the Jade Vessel stance until her ward is thick, freezes the hour, and seals the foe in frost.
- **Traits:** `personality`: Reclusive: stealth +1.6; travel_speed_pct -8; Calm: qi_deviation_pct -2.4; status_resist_pct -6; Just: tam_ma_resist_pct +1.6; stealth -1.6 | `calling`: Strategist: escape_pct +1.2; cultivation_speed_pct -0.5 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Sect-raised: Taken in as a child; the sect is the only home they know. (cultivation_speed_pct +3) | `talent`: Dao-hearted (T3): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +20; tam_ma_resist_pct +12); Deep (T2): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +12; soul_res_pct +6) | `path`: Frost-veined: Ice has entered the meridians; cold to the touch, slow to bleed, slow to warm to anyone. (attack_pct +5 [cold]; dan_doc_resist_pct +6; mi_luc -3); Heart-demon victor: Slew their own heart demon at a breakthrough; calm where others break. (tam_ma_resist_pct +10) | `lifestyle`: Qin player: Plays the guqin; their music steadies or unsettles qi. (tam_ma_resist_pct +2; mi_luc +2) | `coping`: Cold detachment: Copes by feeling nothing at all; people notice. (tam_ma_resist_pct +4; mi_luc -5)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** thuy:86 · **Variant Roots:** bang:84
- **Thiên Phú (6 stats):** ngo_tinh:80, can_cot:60, than_hon:82, khi_van:55, dao_tam:88, mi_luc:56
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `jade-vessel-ice-heart-canon`** — Jade Vessel Ice-Heart Canon (Ngọc Hồ Băng Tâm Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: tam_ma_resist_pct +12; linh_luc_pct +12; ward_efficiency_pct +10; stack_effect_pct +10 [bang, debuff]; stack_duration_pct +12 [bang, debuff]; attack_pct +6 [cold]; status_resist_pct +8 | Unlocks: `heart-in-the-jade-vessel, rime-lotus, clear-heart-mirror`
- **AUX_1 `stilled-hour-sutra`** — Stilled Hour Sutra (Đình Thời Kinh) (Tier 3, Layer 12/15) | Passives/Bonuses: linh_luc_pct +18; tam_ma_resist_pct +12; khi_huyet_pct +12; stack_duration_pct +15; stack_effect_pct +11; art_speed_pct +12 [cold]; status_duration_pct +15; body_shield_pct +5; healing_pct +8; attack_pct +4.5 [cold] | Unlocks: `sleet-volley, stilled-instant, shattering-mantle, frozen-marrow-pact`
- **Unlocked Combat Arts (7 total):**
  - `heart-in-the-jade-vessel` (Heart in the Jade Vessel (Tâm Tại Ngọc Hồ), from `tech:jade-vessel-ice-heart-canon`) — `elem/ice` tags=[cold,stance,ward] cd=6s cost=0.04 c_art=0 | Mechs: states=[jade-vessel,jade-vessel-sealed,lotus-seal]; guards(2); triggers=[art_fired,art_fired,pulse,ward_absorbed,ward_absorbed,pulse,pulse]
    - *Rule:* A held stance (Composed). While you hold it your damaging Ice arts wait and a frost ward grows by 3 % of your health each second; each hit it absorbs lays 1 Ice stack on the attacker for 10 s, 2 while the ward is above half its peak. When the ward reaches 25 % of your health or the foe carries 10 Ice stacks, the stance ends and the ward is released as Cold damage on the foe, 4 % more for each Ice stack it consumes (all of them). Entered while your Lotus Seal Ground is up, the stance keeps the seal (a sealed Vessel: Composed and a Field at once, casting 10 % slower), and the release returns you to the seal.
  - `rime-lotus` (Rime Lotus (Sương Liên), from `tech:jade-vessel-ice-heart-canon`) — `elem/ice` tags=[cold,seal] cd=6s cost=0.04 c_art=1.6 | Mechs: counters=[petal]; split=[0.2, 0.2, 0.2, 0.2, 0.2]; triggers=[hit_landed,hit_landed]
    - *Rule:* A frost lotus opens under the foe in five petals. Each petal that lands lays 1 Ice stack for 8 s; the fifth petal to land (counted across firings) freezes the foe for a breath: its clock stops for 1 s.
  - `clear-heart-mirror` (Clear-Heart Mirror (Băng Tâm Kính), from `tech:jade-vessel-ice-heart-canon`) — `elem/ice` tags=[cold,soul,ward] cd=8s cost=0.03 c_art=0 | Mechs: triggers=[art_fired]
    - *Rule:* For 6 s, the next soul or heart-demon art that would land on you does nothing to you and strikes its caster as Cold damage equal to what it would have taken.
  - `sleet-volley` (Sleet Volley (Tuyết Vũ Tiễn), from `tech:stilled-hour-sutra`) — `elem/ice` tags=[cold,needle,quick] cd=6s cost=0.03 c_art=1.8 | Mechs: charges=3; split=[0.2, 0.2, 0.2, 0.2, 0.2]; triggers=[hit_landed,crit]
    - *Rule:* Holds 3 charges; each firing throws 5 icicles, and every icicle that lands lays 1 Ice stack for 8 s, 2 more if it crits. A spent charge returns after the minimum cooldown, all of them after the full cooldown.
  - `stilled-instant` (Stilled Instant (Đình Thời Ấn), from `tech:stilled-hour-sutra`) — `elem/ice` tags=[cold,seal,stilled] cd=8s cost=0.05 c_art=1 | Mechs: steps(2); statuses=[slowed_time(3s)]; triggers=[hit_landed]
    - *Rule:* Hits and lays Slowed Time; every full 10 Ice stacks on the foe also freeze 0.5 s onto every art timer they have. Fired again against 2 Slowed Time, 10 Ice stacks or two arts of its sutra this pulse, time stops harder (bigger hit, slowest art delayed); a third firing against 15 Ice stacks and either 3 Slowed Time or two sutra arts this pulse eats 10 stacks and delays every art by 2 s.
  - `shattering-mantle` (Shattering Mantle (Toái Băng Giáp), from `tech:stilled-hour-sutra`) — `elem/ice` tags=[cold,ward,mantle] cd=6s cost=0.05 c_art=0 | Mechs: steps(2); triggers=[art_fired,shield_broken,shield_broken]
    - *Rule:* Raises a body shield of 20 % of your health; when it breaks it bursts for a cold hit and 12 Ice stacks, and again for more against a foe with 10 Ice stacks. Fired again with a shield standing, at half health or against 6 Ice stacks it slams down as a huge strike and thickens the shield; a third firing with 12 Ice stacks on the foe and either a shield standing or two arts of its sutra this pulse eats those stacks for a bigger slam and a new shield.
  - `frozen-marrow-pact` (Frozen Marrow Pact (Cốt Băng Khế), from `tech:stilled-hour-sutra`) — `elem/ice` tags=[cold,pact,costly] cd=3s cost=0.02 c_art=1.5 | Mechs: hp_cost=0.06; triggers=[art_fired]
    - *Rule:* Pay 6 % of your health along with a little linh lực to strike. For every 5 Ice stacks on the foe it adds a cold free hit and heals you 1 %, so the colder they are the more the pact gives back.

### 4. Gear & Artifact Sets
- **Named `bt-jade-vessel`** — Jade Vessel of the Ice Heart (Băng Tâm Ngọc Hồ) (G4, base `ho_lo`, el `bang`, fam `ice`) [unique, holder=so_ngoc_ho(MATCH)] | Mods: linh_luc_pct +14; linh_luc_regen_inc_pct +16; stack_duration_pct +30 [bang, debuff]; ward_efficiency_pct +12; tam_ma_resist_pct +33
  - *Item Effect* **Ice in the Vessel**: Jade Vessel of the Ice Heart: while you are Composed, your stance ward regains 2 % of its peak each second (never past it). Out of fights, heart-demon odds at a breakthrough fall by a third while the Vessel is worn (the Vessel's tam_ma_resist_pct 33 line, review R3).
- **Named `bt-pavilion-frost-seal`** — Frost Seal of the Pavilion (Băng Tâm Các Sương Ấn) (G4, base `an`, el `bang`, fam `ice`) [unique, holder=so_ngoc_ho(MATCH)] | Mods: attack_pct +18 [cold]; art_speed_pct +12 [cold]; stack_effect_pct +28 [bang, debuff]; than_thuc_pct +4
- **Named `ice-deep-freeze-ring`** — Deep Freeze Ring (Thâm Đống Giới) (G4, base `nhan`, el `bang`, fam `ice`) [holder=A Nascent Soul Ice cultivator of a northern sect; otherwise Lost under a frozen lake(other)] | Mods: stack_grant +1 [bang, debuff]; art_speed_pct +12 [cold]; stack_duration_pct +25 [bang, debuff]; attack_pct +18 [bang]; linh_luc_regen_inc_pct +15; khi_huyet_pct +10; than_thuc_pct +4
  - *Item Effect* **Deep Freeze (Thâm Đống)**: Each time your Ice stacks on a target cross a multiple of 10, that target's art with the least time left is delayed by 1 s, once every 2 pulses. Closes: your arts cost 10 % more linh luc. | **Closes:** Your arts cost 10 % more linh lực.
- **Artifact Sets (Active & Partial):**
  - **Ice Heart Regalia (Băng Tâm Tam Bảo)** (`bt-regalia`, 2/3 — ACTIVE) | Equipped: `bt-jade-vessel, bt-pavilion-frost-seal` | Missing: `bt-clear-heart-mirror`
    - *Unlocked (2pc):* linh_luc_pct +8; tam_ma_resist_pct +10
    - *Locked (3pc):* none | Effect **The Keeper's Stillness (Chưởng Hồ Chi Tĩnh)**
    - *Set Story:* Tần held all three. The Mirror went to Tiết Hàn Mai in 820 for the Array's last nodes, and Sở Ngọc Hồ has never asked for it back. The Regalia is whole only in one pair of hands, so succession and Tiết's death decide who holds it.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `bang` · **Targets (9):** 1 keystones, 8 notables
  - **KEYSTONE `9001` Frost Seal (Băng Phong)**: stack_effect_pct +150 [bang, debuff]; resist_pen_pct +300 [cold] | Effect **Frost Seal (Băng Phong)**: Your Ice stacks on the foe stop falling off once it holds 10 or more. Closes: Fire arts you slot deal 50 % less. | **CLOSES (Downside):** arts of Fire (Hỏa) you slot deal 50 % less
  - `notable 765` **Still Ice (Tĩnh Băng)**: ngo_tinh +0.8; resist_pct +150 [cold]
  - `notable 768` **Frost Seed (Sương Chủng)**: attack_pct +8 [bang]; stack_effect_pct +20 [bang, debuff]
  - `notable 5227` **Frost Shield (Hàn Thuẫn)**: resist_pct +150 [cold]; defense_pct +4
  - `notable 5203` **Frost Bloom (Sương Hoa)**: stack_duration_pct +25 [bang, debuff]; attack_pct +8 [bang]
  - `notable 5202` **Snow Lotus (Tuyết Liên)**: stack_duration_pct +31.2 [bang, debuff]; stack_effect_pct +15 [bang, debuff]
  - `notable 7677` **Frozen Ward (Băng Hộ)**: defense_pct +4; ward_efficiency_pct +4
  - `notable 7687` **Icicle Crown (Băng Quan)**: crit_chance_pct +7.5 [cold]; ward_efficiency_pct +3
  - `notable 4912` **Black Abyss (Huyền Uyên)**: linh_luc_pct +5; linh_luc_regen_inc_pct +3.7
- **The Way:** canonical=`bang` · facet=`Đông Kết (Freezing)` · unlocked=`bang` · scripted=`none`
  - **Way `bang` (Băng Đạo — Băng Tâm):** Ice — Ice Heart. Cost-locking Ice debuff stacks, layered Glacier ward shields, Frozen Clock timer delays, and Cold shatter bursts. (theme_stats: `attack_pct, body_shield_pct, cast_ward_duration_pct, crit_damage_pct, defense_pct, escape_pct, evade_pct, khi_huyet_pct, resist_pct, resist_pen_pct, stack_duration_pct, stack_effect_pct, status_duration_pct, status_resist_pct, tam_ma_resist_pct, ward_efficiency_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `58461.0` (Global Rank `#19`, Realm Pct `65.0%`, vs Realm Median `1.015x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`7` · mechanic_arts=`7` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`charges, counters, debuff, effects, guards, heal, hp_cost, shield, split, states, statuses, steps`
- **Synergy & Coherence:** focal=`ice` (5 layers) · enabler_layers=`4` · coherence=`100.0%` (`22` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Ice · 5-layer synergy · 7 mechanic arts (8 roles) · 100% coherent · 65% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_set_or_keystone_apex` (gear): Complete Artifact Set (full_sets >=1) OR Apex Keystone Web (keystones >=3 & tree.targets >=10) [full_sets=0/1 (active=1), ks=1/3 & targets=9/10]; `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=9/7, keystones=1, aux=1]

---

## #30 — Đồng Hồng Lô (童紅爐) [`dong_hong_lo`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 2) · Age 440y · Sex `M` · Tier `A` · CL `7` / BL `8`
- **Name Gloss:** The red furnace
- **Sect / Rank / Role:** Hồng Lô Cốc (chinh/minor; Valley of the Red Furnace) | Rank: tong_chu | Role: Head of Hồng Lô Cốc since 930 (A028); the furnace that is said never to cool
- **Wants:** To form his Nascent Soul over the Red Furnace before his years run out, as Úy Thanh Diễm did over the green one.
- **Secret:** The bill of sale he sealed in 1144 gives Băng Tâm one boat of ash at the 1144 price in every ten years. This season Viên Chước has come for a whole boat, and Đồng is making up the difference to the ash count from the fire jade he saved for his Nascent Soul pill. Phòng Tẫn Thủ sells it for him to the outside crews.
- **Authored Build Thesis (`build_note`):** The furnace that never cools: two recipes in one season over volcanic fire. In a fight he piles Burn and lets it wait.
- **Traits:** `personality`: Diligent: mission_income_pct +3.4; healing_taken_pct -4.8; Stubborn: status_resist_pct +6; escape_pct -2.4; Deceitful: stealth +1.6; tam_ma_resist_pct -1.6 | `calling`: Alchemist: alchemy_success +0.4; khi_huyet_pct -2 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Sect-raised: Taken in as a child; the sect is the only home they know. (cultivation_speed_pct +3) | `talent`: Deep (T2): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +12; soul_res_pct +6) | `path`: Fire-tempered: Fire runs hot in them: quick temper, quick pulse, quick hand. (attack_pct +5 [fire]; art_speed_pct +3) | `lifestyle`: Born teacher: Cannot see talent without wanting to shape it. (cultivation_speed_pct +1) | `health`: Fire poison: Pill fire or forge fire turned inward; feverish, irritable. (tam_ma_resist_pct -4)

### 2. Stats & Foundation
- **Archetype:** `dan_su` · **Root Elements:** hoa:84, moc:58 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:74, can_cot:64, than_hon:72, khi_van:62, dao_tam:72, mi_luc:52
- **Skills:** dan_dao:9, luyen_khi:3

### 3. Techniques & Unlocked Combat Arts
- **MAIN `red-sun-scripture`** — Red Sun Scripture (Xích Nhật Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: linh_luc_pct +12; art_speed_pct +10 [fire]; damage_more +3 [fire]; stack_effect_pct +8; art_cost_pct -8 [fire]; stack_duration_pct +4 | Unlocks: `brazier-form, flint-volley, furnace-heart, twin-flame-echo`
- **AUX_1 `water-over-fire-canon`** — Water Over Fire Canon (Ký Tế Lô Kinh) (Tier 2, Layer 10/12) | Passives/Bonuses: alchemy_success +6; linh_luc_pct +15; attack_pct +8 [fire]; attack_pct +6 [cold]; healing_pct +10; stack_effect_pct +12 [hoa, debuff]; stack_duration_pct +12 [hoa, debuff]; status_resist_pct +8 | Unlocks: `furnace-heart, steam-from-the-jacket, the-pot-is-finished`
- **Unlocked Combat Arts (7 total):**
  - `brazier-form` (Brazier Form (Lô Hỏa Thế), from `tech:red-sun-scripture`) — `elem/fire` tags=[fire,buff,stance] cd=6s cost=0.03 c_art=0 | Mechs: states=[brazier]; triggers=[art_fired,was_hit,tick_dealt]
    - *Rule:* Toggles Brazier Form: 15 % more damage, 8 % less damage taken and 15 % slower arts, but Ember Rain is suppressed. In the form every hit you take lays 2 Burn stacks on the attacker, and each Burn tick you deal mends you a little.
  - `flint-volley` (Flint Volley (Đả Thạch Liên Hỏa), from `tech:red-sun-scripture`) — `elem/fire` tags=[fire,palm,quick] cd=9s cost=0.03 c_art=1 | Mechs: debuff=2stk/6s; steps(1); charges=3; triggers=[art_fired]
    - *Rule:* Holds 3 charges: each firing is a Fire hit that lays 2 Burn stacks for 6 s, and a spent charge refires after the minimum cooldown. Every quick Fire art you fire quickens all your arts by 4 % for 3 s, stacking. With 6 Fire buff stacks or 15 Burn on the foe, and another Red Sun art fired in the last 3 s, the firing becomes a Flashfire: four hits at nine tenths strength, spending up to 6 of your Fire buff stacks.
  - `furnace-heart` (Furnace Heart (Lô Tâm Tích Nhiệt), from `tech:red-sun-scripture`) — `elem/fire` tags=[fire,seal,heat] cd=4s cost=0.04 c_art=1.5 | Mechs: steps(1); counters=[heat]; triggers=[hit_landed,art_fired,always]
    - *Rule:* Every Fire hit you land builds 1 Heat and this art builds 3 (no cap; Heat fades slowly), and each Heat adds 1 % more Fire damage. When you have 4 Heat and either the foe has 15 Burn stacks or you fired two arts of the Red Sun Scripture within 3 s, this art vents: it hits two and a half times as hard, burns off up to 60 Burn stacks as Fire free hits (each stack burnt is one more free hit, no cap) and spends 4 Heat.
  - `twin-flame-echo` (Twin Flame Echo (Song Diễm Hưởng), from `tech:red-sun-scripture`) — `elem/fire` tags=[fire,palm,echo] cd=3s cost=0.03 c_art=1.6 | Mechs: steps(1); counters=[twin]; triggers=[art_fired,step_unlocked]
    - *Rule:* Every Fire art you fire counts a Twin flame (up to 3). At 3 flames and in Brazier Form, or with 30 Burn on the foe, or after three Red Sun arts in 3 s, this art blooms: it hits two and a fifth times as hard and your last art fires again at three quarters strength, spending the flames.
  - `steam-from-the-jacket` (Steam from the Jacket (Lô Giáp Chưng Khí), from `tech:water-over-fire-canon`) — `elem/water` tags=[cold,water,seal,steam,heal] cd=5s cost=0.04 c_art=1.6 | Mechs: counters=[steam_spent,steam_leech]; triggers=[hit_landed,hit_landed]
    - *Rule:* A Water hit that turns every 3 Burn stacks on the foe into a burst of steam (spending all Burn stacks, 0.45 Fire + 0.45 Cold per 3 stacks) and heals you for a third of the steam burst's damage.
  - `the-pot-is-finished` (The Pot Is Finished (Ký Tế), from `tech:water-over-fire-canon`) — `elem/fire` tags=[fire,water,seal,buff] cd=8s cost=0.04 c_art=0 | Mechs: counters=[ky_te]; guards(1); triggers=[art_fired,always,pulse]
    - *Rule:* Enters the Ký Tế posture for 8 s (tracked beside any form stance without overwriting Brazier Form) and kindles 1 Fire buff stack and 1 Water buff stack for 6 s. While active and both a Fire and a Water buff stack hold, heal arts recharge 25 % faster (about 1 s sooner; pill timing awaits the Alchemy pass) and Fire arts cost 20 % less linh lực. If either stack runs out before the 8 s end, the posture breaks and you take a small Fire hit (0.6 c).
  - `gourd-swallows-flame` (Gourd Swallows the Flame (Hồ Lô Thôn Diễm), from `item:fire-furnace-mouth-gourd`) — `elem/fire` tags=[fire,artifact] cd=4s cost=0.04 c_art=2.7 | Mechs: steps(1)
    - *Rule:* The gourd drinks the flames on the foe: a Fire hit. With 10 Burn stacks or more on the foe, it swallows 5 of them and spits them back as a hit 2.2 times as hard.

### 4. Gear & Artifact Sets
- **Named `hlo-nine-year-ember`** — Nine-Year Ember (Cửu Niên Tẫn) (G4, base `huong_lo`, el `hoa`, fam `fire`) [unique, holder=dong_hong_lo(MATCH)] | Mods: attack_pct +20 [fire]; stack_duration_pct +30 [hoa, debuff]; linh_luc_regen_inc_pct +14; resist_pct +100 [cold]
  - *Item Effect* **It Does Not Cool**: Nine-Year Ember: your Burn stacks on a foe wait when the foe evades any of your strikes (refreshed to at least 6 s); once a fight, when a cleanse puts out more than 5 of your Burn stacks, the ember restores them (8 s).
- **Named `hlo-coal-carrier-ring`** — Coal-Carrier's Ring (Đảm Thán Giới) (G3, base `nhan`, el `hoa`, fam `fire`) [unique, holder=dong_hong_lo(MATCH)] | Mods: stack_effect_pct +20 [hoa, debuff]; art_speed_pct +10 [fire]; linh_luc_regen_inc_pct +10; resist_pct +120 [fire]
- **Named `fire-furnace-mouth-gourd`** — Furnace-Mouth Gourd (Lô Khẩu Hồ Lô) (G2, base `ho_lo`, el `hoa`, fam `fire`) | Mods: attack_pct +16 [fire]; stack_effect_pct +16 [hoa, debuff]; linh_luc_pct +6; art_speed_pct +5 [fire]
  - *Item Effect* **Kindled Wound**: Your Fire parts deal more to a target bearing your Burn: L5 +15, scope fire.
- **Artifact Sets (Active & Partial):**
  - **Water Over Fire (Thủy Hỏa Ký Tế)** (`hlo-ky-te`, 2/3 — ACTIVE) | Equipped: `hlo-nine-year-ember, hlo-coal-carrier-ring` | Missing: `hlo-snow-melt-gourd`
    - *Unlocked (2pc):* healing_pct +8; attack_pct +8 [fire]; linh_luc_pct +5
    - *Locked (3pc):* none | Effect **Ký Tế (Water Over Fire)**
    - *Set Story:* The censer holds the fire and the gourd holds the water, and the canon says an alchemist needs both; the founder's coal ring is the hand that tends them. Đồng carries the ember and the ring, Tần carries the gourd. The valley says the next head will be whoever wears all three. Đồng has not offered the ember, and Tần has not asked for it.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `hoa` · **Targets (6):** 1 keystones, 5 notables
  - **KEYSTONE `2978` Alchemist's Heart (Đan Tâm)**: pill_effect_pct +25; alchemy_success +5.5; free_slots +1 [pill] | Effect **Alchemist's Heart (Đan Tâm)**: The first pill you take in each fight counts twice. Closes: pill toxicity fades half as fast. | **CLOSES (Downside):** pill toxicity fades half as fast
  - `notable 2297` **Furnace Heart (Lô Tâm)**: than_hon +1.33; alchemy_success +1.4
  - `notable 2382` **Pill Cauldron (Đan Đỉnh)**: pill_effect_pct +4; alchemy_success +1.4
  - `notable 2349` **Nine Turns (Cửu Chuyển)**: alchemy_success +1.8; pill_effect_pct +3
  - `notable 2312` **Divided Furnace Flame (Đan Hỏa Phân Lô)**: alchemy_success +1.4
  - `notable 2739` **Volcano (Hỏa Sơn)**: linh_luc_pct +4; attack_pct +6 [fire] | Effect **Eruption (Bộc Phát)**: Your costly Fire arts (cost share 10 % or more, the costly tag) deal L5 +15.
- **The Way:** canonical=`hoa` · facet=`Đan Hỏa (Pill Fire)` · unlocked=`hoa` · scripted=`none`
  - **Way `hoa` (Hỏa Đạo — Phần Thiên):** Fire — Burning Heaven. Unbounded Burn stacks, Lava conversion, Pill Fire alchemy, Ash bursts, and Phoenix rebirth. (theme_stats: `alchemy_success, attack_pct, block_rating, crit_damage_pct, dan_doc_resist_pct, evade_pct, healing_pct, health_regen_pct, khi_huyet_pct, pill_effect_pct, resist_pct, resist_pen_pct, stack_duration_pct, stack_effect_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `36033.1` (Global Rank `#130`, Realm Pct `56.6%`, vs Realm Median `1.018x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`7` · mechanic_arts=`7` · roles=`counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, charges, counters, debuff, effects, guards, heal, states, steps`
- **Synergy & Coherence:** focal=`fire` (5 layers) · enabler_layers=`4` · coherence=`100.0%` (`16` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Fire · 5-layer synergy · 7 mechanic arts (7 roles) · 100% coherent · 57% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_set_or_keystone_apex` (gear): Complete Artifact Set (full_sets >=1) OR Apex Keystone Web (keystones >=3 & tree.targets >=10) [full_sets=0/1 (active=1), ks=1/3 & targets=6/10]; `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=6/7, keystones=1, aux=1]

---

## #31 — Doãn Ngọc Hành (尹玉衡) [`doan_ngoc_hanh`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 0) · Age 440y · Sex `M` · Tier `A` · CL `8` / BL `8`
- **Name Gloss:** Ngọc Hành is the fifth star of the Northern Dipper, the one that weighs
- **Sect / Rank / Role:** Thiên Xu Tông (trung/great; Sect of the Heavenly Pivot) | Rank: tong_chu | Role: Head of Thiên Xu Tông and keeper of the Bắc Thần Ấn
- **Wants:** To hand on a Compact that holds without him, and to keep Thính Vũ from the war it is building toward without fighting it.
- **Secret:** He knows that in 803 the whole guard of Tinh Tủy Mạch was called down to Chiết Kích Nguyên as reinforcements and none came back, so the post stood empty until 806, though no order ever withdrew it (N-thien_xu-04). Under the Compact's own wording an unwatched wild vein might have let Băng Tâm's claim stand. He refused the petition so the Pivot would never lose land by a ruling, and sealed the archive's guard roll for 803 with his own hand. He does not know a second copy was filed among the dead lists of that year, or that it has left the archive. Since a night at the ridge palace in 1154, when Hoa Triêu Dương (hoa_trieu_duong) played him eight airs on what he took for a ridge flute, he cannot hear the seat's single dusk bell without counting eight strokes. He decided for the war the next morning. He lets Bách Vong Ngôn's forbidden zither go, and could not say why. He refuses Ngũ Trấn Bắc's writ each spring because Thính Vũ's spymaster Nhiếp Vô Thanh writes to him through the clerk Tào Mặc Toán, and her numbers are half of Phòng Bách Kế's.
- **Authored Build Thesis (`build_note`):** The Pivot's cautious keeper: stands in the Seven-Star Array behind stone wardens and weighs the foe.
- **Traits:** `personality`: Arbitrary: stealth +1.6; tam_ma_resist_pct -1.6; Cautious: evade_pct +1.6; khi_huyet_pct -4; Calm: qi_deviation_pct -2.4; status_resist_pct -6 | `calling`: Strategist: escape_pct +1.2; cultivation_speed_pct -0.5 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Scholar's child: Grew up among books and examinations; reads old script. (than_thuc_pct +4) | `talent`: Unshaken (T2): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +12; tam_ma_resist_pct +6); Brilliant (T2): Comprehension (ngộ tính) gift. (ngo_tinh +12; cultivation_speed_pct +3) | `path`: Array mind: Sees the world as lines and nodes; lays arrays without thinking. (formation_power_pct +8) | `lifestyle`: Go player: Plays weiqi; sees ten moves ahead in politics too. (formation_power_pct +3)

### 2. Stats & Foundation
- **Archetype:** `tran_su` · **Root Elements:** kim:80, tho:78 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:80, can_cot:58, than_hon:78, khi_van:60, dao_tam:84, mi_luc:66
- **Skills:** tran_phap:8

### 3. Techniques & Unlocked Combat Arts
- **MAIN `heavenly-pivot-true-canon`** — Heavenly Pivot True Canon (Thiên Xu Chân Kinh) (Tier 3, Layer 10/15) | Passives/Bonuses: defense_pct +12; than_thuc_pct +12; tam_ma_resist_pct +10; stack_effect_pct +16 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; attack_pct +8 [kim]; damage_more +3 [kim]; linh_luc_regen_inc_pct +16 | Unlocks: `the-pivot-does-not-turn, mountain-stance, weigh-the-heart, north-star-writ, stone-warden-call`
  - *Tech Effect* **The Pole Draws from the Vein (Xu Cực Dẫn Mạch)**: Heavenly Pivot True Canon, a passive art from layer 4 (authored wish d8): while you are Composed, you regain 0.2 % of your maximum linh lực each second for every 3 Earth stacks (Weights) on the foe, rounded down, with no cap.
- **AUX_1 `deep-vein-scripture`** — Deep Vein Scripture (Thâm Mạch Kinh) (Tier 3, Layer 10/15) | Passives/Bonuses: linh_luc_pct +15; lifespan_years +10; tam_ma_resist_pct +10; art_cost_health_pct +30; stack_effect_pct +16 [tho]; stack_duration_pct +20 [tho]; damage_more +2 [tho]; leech_health_pct +10; healing_pct +4 | Unlocks: `quarry-offering, stone-warden-call, millstone-palm, aftershock-slam`
- **Unlocked Combat Arts (8 total):**
  - `the-pivot-does-not-turn` (The Pivot Does Not Turn (Xu Bất Chuyển), from `tech:heavenly-pivot-true-canon`) — `elem/earth` tags=[earth,formation] cd=4s cost=0.03 c_art=0 | Mechs: counters=[pivot,pivot_half]; triggers=[art_fired,pulse,hit_landed,always,art_fired,art_fired,art_fired,art_fired,art_fired]
    - *Rule:* A still stance, held as a self-state (it takes no stance slot, so it lives beside Mountain Stance). Once raised it stays for the fight: while you are Composed, the foe gains 1 Earth stack (a Weight) for 10 s every 2 s, and each hit of your companions and summons lays 1 more (once a second: the flying edges orbiting the fixed point); your Metal arts deal 4 % more for each Earth stack on the foe, with no cap. Firing a movement art ends it, and the foe keeps only half of its Earth stacks (rounded down, laid again for 10 s). Each firing counts as a formation art.
  - `mountain-stance` (Mountain Stance (Trấn Sơn Thế), from `tech:heavenly-pivot-true-canon`) — `elem/earth` tags=[earth,stance,mountain] cd=4s cost=0.03 c_art=0 | Mechs: states=[mountain]; counters=[strata]; triggers=[art_fired,was_hit,was_hit]
    - *Rule:* Toggles a stance: you strike and cast slower and take less damage, and every hit you take adds an Earth stack for 12 s and a Stratum, and is answered by a free Physical hit of 0.6 (once every 3 s). Firing it again leaves the stance.
  - `weigh-the-heart` (Weigh the Heart (Quyền Tâm), from `tech:heavenly-pivot-true-canon`) — `phys/metal` tags=[metal,judgement,heavy] cd=6s cost=0.05 c_art=3 | Mechs: triggers=[always,always,always,always,always,always,always,always,always,always,hit_landed]
    - *Rule:* A judgement art: a Metal (Physical) hit that deals 3 % more for every element stack the foe carries (Fire, Water, Earth, Metal, Wood, Ice, Thunder, Wind and Light debuff stacks: every engine element pile, no cap), then strips 2 stacks from the foe's largest buff pile (the engine's reading of "its two longest buffs"). It cannot crit; the sect says a verdict should not be lucky.
  - `north-star-writ` (North Star Writ (Bắc Thần Hịch), from `tech:heavenly-pivot-true-canon`) — `phys/metal` tags=[metal,seal,writ] cd=8s cost=0.04 c_art=1.4 | Mechs: counters=[named]; triggers=[art_fired,always,pulse]
    - *Rule:* A writ under the Pole Star's seal (a seal art): a Metal strike that Names the foe for 8 s. While it is Named your companions and summons deal 30 % more to it, and each second it is above half its health it takes Withering for 2 s (a curse: it takes half healing).
  - `stone-warden-call` (Stone Warden Call (Thạch Vệ Triệu), from `tech:heavenly-pivot-true-canon`) — `elem/earth` tags=[earth,summon,cairn] cd=9s cost=0.08 c_art=0.8 | Mechs: steps(2); triggers=[art_fired,always,step_unlocked,step_unlocked]
    - *Rule:* Raises a stone warden for 14 s that strikes for 0.7 Physical every 3 s, 8 % faster per 3 Earth stacks you hold. Fired again with 6 Earth stacks it spends 6 for a second warden; then with 12 stacks and either 3 deep-vein arts in 10 s, under half health or a Slowed foe it spends 12 for two fast wardens and a 4 times slam.
  - `quarry-offering` (Quarry Offering (Thạch Tế), from `tech:deep-vein-scripture`) — `elem/earth` tags=[earth,heavy,offering] cd=5s cost=0.08 c_art=0.8 | Mechs: buff=2stk/10s; steps(2); hp_cost=0.07; triggers=[art_fired,always,step_unlocked,step_unlocked]
    - *Rule:* Costs 7 % of your health as well as linh lực, gives 8 Earth stacks for 15 s, and every 5 Earth stacks you hold make your Earth hits deal 3 % more (no cap). Fired again with 8 stacks it spends 8 for a 1.8 times hit and heals 5 %; then with 14 stacks and either 3 deep-vein arts in 8 s or under 40 % health it spends 14 for a 4.5 times Sundering hit and heals 10 %.
  - `millstone-palm` (Millstone Palm (Ma Thạch Chưởng), from `tech:deep-vein-scripture`) — `elem/earth` tags=[earth,palm,millstone,quick] cd=6s cost=0.07 c_art=0.6 | Mechs: debuff=2stk/6s; statuses=[bleed(s)]; convert=phys(50%); triggers=[hit_landed]
    - *Rule:* Half of this Earth hit lands as Physical, meeting body defences instead, and it lays 2 Earth stacks and a Bleed. Every 4 Earth stacks on the foe grind a further Bleed into it on each landing.
  - `aftershock-slam` (Aftershock Slam (Dư Chấn Kích), from `tech:deep-vein-scripture`) — `elem/earth` tags=[earth,slam,heavy,quake] cd=9s cost=0.08 c_art=0.7 | Mechs: counters=[quake]; triggers=[art_fired,art_fired]
    - *Rule:* Every heavy art you fire, this one included, counts a tremor. Each third tremor repeats the art that just fired at half strength.

### 4. Gear & Artifact Sets
- **Named `tx-bac-than-an`** — North Star Seal (Bắc Thần Ấn) (G4, base `an`, el `tho`, fam `earth`) [unique, holder=doan_ngoc_hanh(MATCH)] | Mods: attack_pct +20 [tho]; stack_effect_pct +34 [tho, debuff]; stack_duration_pct +36 [tho, debuff]; status_duration_pct +16; than_thuc_pct +5
  - *Item Effect* **Sealed Writ**: North Star Seal: the first foe you strike with a seal art each fight (the first seal-tagged hit that lands) is Sealed for 4 s: its guard is broken open (Exposed, the engine's reading of "its wards hold half their value") and each second its largest buff pile is stripped (the engine's reading of "it cannot gain new buffs").
- **Named `tx-seven-star-flag`** — Seven-Star Array Flag (Thất Tinh Trận Kỳ) (G4, base `ky`, el `tho`, fam `earth`) [unique, holder=doan_ngoc_hanh(MATCH)] | Mods: stack_effect_pct +28 [tho, buff]; stack_duration_pct +34 [tho, buff]; attack_pct +12 [kim]; than_thuc_pct +5; khi_huyet_pct +8
  - *Item Effect* **Seven Lamps Turn**: Seven-Star Array Flag: each formation art you fire (an art tagged formation, such as The Pivot Does Not Turn or Plant the Stele) lights one of seven star-lamps. At the seventh, your ward holds twice as much for 5 s (the engine's reading of "your next ward is doubled") and the foe gains 2 Earth stacks for 10 s; then the lamps go out.
- **Base `giap`** (Giáp, G3, el `kim`, roles=body_gear) | common_ward=Black Tortoise Shell (Huyền Quy Giáp) (phys:70.2)
- **Artifact Sets (Active & Partial):**
  - **Regalia of the Pivot (Thiên Xu Tam Bảo)** (`tx-pivot-regalia`, 2/3 — ACTIVE) | Equipped: `tx-bac-than-an, tx-seven-star-flag` | Missing: `tx-heavenly-weight`
    - *Unlocked (2pc):* than_thuc_pct +6; stack_effect_pct +12 [tho, debuff]
    - *Locked (3pc):* none | Effect **Seal and Weight in One Hand (Ấn Quyền Đồng Thủ)**
    - *Set Story:* The founder's rule since 510: the one who seals does not weigh. The head holds the Seal and the Flag; the Chief Judge holds the Weight. The set has been whole twice: in Chung Hoài Cực's hands before he gave the Weight away, and for one day in 1188, when Doãn Ngọc Hành asked Phương Trực Ngôn for the Weight and judged Băng Tâm's petition himself (N-thien_xu-09). He returned it the next morning. She has not forgiven it.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `tho` · **Targets (9):** 2 keystones, 7 notables
  - **KEYSTONE `8999` Layered Earth (Hậu Thổ Tích)**: block_rating +75; defense_pct +20 | Effect **Layered Earth (Hậu Thổ Tích)**: Each hit you block raises your defence by 3 % until the fight ends, cap +30. Closes: your evade counts nothing. | **CLOSES (Downside):** your evade counts nothing
  - **KEYSTONE `3839` Earth Vein Tap (Địa Mạch Dẫn)**: formation_power_pct +25; linh_luc_regen_inc_pct +31.2 | Effect **Earth Vein Tap (Địa Mạch Dẫn)**: While your own formation stands, linh lực regeneration +50 % increased; with none, none. Closes: no linh lực regeneration while no formation of yours stands. | **CLOSES (Downside):** no linh lực regeneration while no formation of yours stands
  - `notable 3461` **Mountain Hollow (Sơn Cốc)**: khi_huyet_pct +6.6; resist_pct +125 [physical]
  - `notable 4141` **Serpent Spear (Xà Mâu)**: attack_pct +6 [kim]; accuracy_pct +8
  - `notable 723` **Metal Marrow (Kim Tủy)**: can_cot +1.33; attack_pct +6 [kim]
  - `notable 3214` **Array Flag (Trận Kỳ)**: formation_power_pct +4; than_thuc_pct +3
  - `notable 3236` **Array Gate (Trận Môn)**: attack_pct +6 [formation]; art_speed_pct +10 [formation]
  - `notable 3019` **Formation Within a Formation (Trận Trung Trận)**: formation_power_pct +2
  - `notable 4307` **Golden Bell (Kim Chung Tráo)**: defense_pct +5; ward_efficiency_pct +3
- **The Way:** canonical=`hoang` · facet=`Thánh Chỉ (Decrees) / Long Ỷ (the Throne)` · unlocked=`hoang` · scripted=`none`
  - **Way `hoang` (Hoàng Đạo — Nhân Hoàng):** Sovereignty — Emperor of Men. Imperial majesty that weakens lesser rivals, pre-fight Decrees, a growing treasury, regional tributes, and the Dragon Throne. (theme_stats: `artifact_power_pct, attack_pct, co_duyen_pct, dao_tam, defense_pct, formation_power_pct, khi_huyet_pct, khi_van, mission_income_pct, resist_pct, status_duration_pct, status_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `57682.2` (Global Rank `#23`, Realm Pct `55.0%`, vs Realm Median `1.002x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`8` · mechanic_arts=`8` · roles=`companion_summon, counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, convert, counters, debuff, effects, heal, hp_cost, qi_restore, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`earth` (5 layers) · enabler_layers=`4` · coherence=`100.0%` (`18` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Earth · 5-layer synergy · 8 mechanic arts (8 roles) · 100% coherent · 55% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_signature_armory` (gear): Full 3/3 Named Artifacts (>=2 holder-bound OR >=2 custom item features) [named=2/3, holder_bound=2/2, item_feat=2/2]; `lv9_set_or_keystone_apex` (gear): Complete Artifact Set (full_sets >=1) OR Apex Keystone Web (keystones >=3 & tree.targets >=10) [full_sets=0/1 (active=1), ks=2/3 & targets=9/10]

---

## #32 — Diêm Tử Tô (閻紫蘇) [`diem_tu_to`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 1) · Age 200y · Sex `M` · Tier `A` · CL `6` / BL `8`
- **Name Gloss:** Perilla (his herb name)
- **Sect / Rank / Role:** Yên Quang Các (chinh/minor; Pavilion of the Hazy Light) | Rank: thai_thuong | Role: Grand elder and co-founder (1065); keeps the Dusk Field at the old seat and has not lit a furnace since 1150
- **Wants:** To light a furnace once more before he dies, for Văn Đương Quy's Kết Đan, and to know why Vi changed the recipe.
- **Secret:** Sorting her notes for the move in 1187, he found that Vi changed the recipe of her breakthrough pill the night before. She added a dusk herb she had bought at Lạc Đan Thanh's stall in Vật Hoa Thị (A186), because the drought had thinned the bed grown from Hàn Thanh Cao's seed. He does not know whether Lạc sold her a bad herb or whether she asked him for one. He has never asked, because either answer would end something. This spring Lạc sent word that he will tell, for one pill brewed in the Cold Furnace, and Chử Hồng Diệp's (chu_hong_diep) letter came the same month with a recipe very like Vi's.
- **Authored Build Thesis (`build_note`):** The cold furnace: great healing he will not spend.
- **Traits:** `personality`: Calm: qi_deviation_pct -2.4; status_resist_pct -6; Reclusive: stealth +1.6; travel_speed_pct -8; Compassionate: healing_pct +4.8; mission_income_pct -3.4 | `calling`: Alchemist: alchemy_success +0.4; khi_huyet_pct -2 | `gained`: Grieving: cultivation_speed_pct -3.6; trigger: bereaved | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Keen (T1): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +6) | `path`: Pill-taster: Tastes a pill's flaws on the tongue; has eaten thousands. (alchemy_success +4; dan_doc_resist_pct +6) | `lifestyle`: Tea master: Keeps a tea ritual; spirit teas calm the mind. (tam_ma_resist_pct +3) | `coping`: Hides in seclusion: Copes by closing the door and refusing the world. (cultivation_speed_pct +2; mi_luc -4)

### 2. Stats & Foundation
- **Archetype:** `dan_su` · **Root Elements:** moc:62, tho:46 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:76, can_cot:54, than_hon:66, khi_van:44, dao_tam:62, mi_luc:46
- **Skills:** dan_dao:9, linh_thuc:6

### 3. Techniques & Unlocked Combat Arts
- **MAIN `verdant-cycle-scripture`** — Verdant Cycle Scripture (Thanh Hoàn Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: khi_huyet_pct +12; stack_effect_pct +8 [moc]; stack_duration_pct +10 [moc]; healing_pct +6; art_cost_pct -6; health_regen_inc_pct +8; art_speed_pct +4 [moc] | Unlocks: `seed-of-spring, rooted-form, second-spring, harvest-bloom`
- **AUX_1 `gathered-haze-canon`** — Gathered Haze Canon (Ngưng Yên Kinh) (Tier 2, Layer 9/12) | Passives/Bonuses: khi_huyet_pct +12; lifespan_years +10; healing_pct +14; health_regen_inc_pct +20; stack_effect_pct +14 [moc, buff]; stack_duration_pct +15 [moc]; art_speed_pct +8 [moc] | Unlocks: `the-haze-gathers, second-spring`
- **AUX_2 `evening-haze-furnace`** — Evening Haze Furnace Art (Yên Quang Lô Pháp) (Tier 1, Layer 9/9) | Passives/Bonuses: alchemy_success +5; healing_pct +8; stack_effect_pct +10 [moc, buff]; stack_duration_pct +12 [moc]; status_duration_pct +10 [curse]; art_cost_pct -5 [moc] | Unlocks: `dusk-haze, bank-the-furnace`
- **Unlocked Combat Arts (7 total):**
  - `seed-of-spring` (Seed of Spring (Xuân Chủng), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,seed,quick] cd=5s cost=0.04 c_art=1.1 | Mechs: buff=4stk/8s; empower(2); counters=[seed]; triggers=[hit_landed,hit_landed]
    - *Rule:* Hits and gives you 4 Wood stacks for 8 s; each landing banks a Seed (up to 3), and your next art fired, whatever it is, sprouts every banked Seed into 4 more Wood stacks on you, 3 Poison on the foe and a 1.5 % heal. Fired with 4 Seeds (spent; every Wood art you land plants one) and 8 Wood stacks on you, the hit lands 3.5 times as hard; or with 8 Poison stacks on the foe (eaten, every 4 also a Chaos hit) it lands 2.5 times as hard.
  - `rooted-form` (Rooted Form (Cắm Rễ Thế), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,buff,stance,form] cd=6s cost=0.03 c_art=0 | Mechs: states=[rooted]; counters=[seed]; triggers=[art_fired,pulse,pulse]
    - *Rule:* Toggles Rooted Form: health regeneration, healing and damage reduction up, arts 20 % slower, and Thorn Rain is suppressed. Each pulse in the form puts 2 Poison stacks on the foe and plants a Seed, plus 2 more Poison for every 10 Wood stacks you hold.
  - `second-spring` (Second Spring (Tái Xuân), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,heal,spring] cd=8s cost=0.05 c_art=0 c_heal=2.5 | Mechs: steps(2); counters=[spring,seed]; guards(1); triggers=[heal_restored,heal_restored]
    - *Rule:* Heals you when you are at 95 % health or less. Every heal from a healing art counts a Spring, and at 3 Springs your last art fires again at 40 % (once more per further 3), resetting the count. Fired with 6 Wood stacks, 2 Seeds or in Rooted Form it heals more and strikes; the firing after that, with 3 Springs or you at 40 % health or less, heals hugely, strikes for a great hit and fires your last art again in full.
  - `harvest-bloom` (Harvest Bloom (Thu Hoạch Khai Hoa), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,poison,bloom,heavy] cd=6s cost=0.05 c_art=1.6 | Mechs: debuff=2stk/8s; empower(3); counters=[seed]; triggers=[empowered]
    - *Rule:* A heavy Wood hit that lays 2 Poison stacks for 8 s. With 12 Poison stacks on the foe it harvests them, every 2 blooming as a Chaos hit and a heal; or it spends 4 Seeds, or 10 of your own Wood stacks (every 5 blooming as a Chaos hit). Any harvest hits four times as hard and ripples once more.
  - `the-haze-gathers` (The Haze Gathers (Yên Ngưng), from `tech:gathered-haze-canon`) — `elem/wood` tags=[wood,heal] cd=10s cost=0.04 c_art=0 | Mechs: counters=[gather_sec,gather_bank]; guards(2); triggers=[art_fired,always,pulse,pulse,pulse,pulse,pulse]
    - *Rule:* For 10 s, health regeneration is suspended (hregen_inc -1000) and each pulse banks 0.5 % plus 0.1 % per Wood buff stack into gather_bank; at the end of the 10 s, the banked healing is released at 160 % as one heal.
  - `dusk-haze` (Dusk Haze (Vãn Yên), from `tech:evening-haze-furnace`) — `elem/wood` tags=[wood,field] cd=8s cost=0.04 c_art=0 | Mechs: counters=[haze_sec]; guards(1); triggers=[art_fired,pulse]
    - *Rule:* Raises a cloud of medicinal haze for 6 s (tracked by haze_sec, leaving Rooted Form intact): each second you gain 1 Wood buff stack (8 s) and the foe gains 1 Wood poison stack (8 s) and 1 Slowed Time stack (1 s).
  - `bank-the-furnace` (Bank the Furnace (Phong Lô), from `tech:evening-haze-furnace`) — `elem/wood` tags=[wood,heal] cd=7s cost=0.03 c_art=0 | Mechs: counters=[haze_sec]; guards(2); triggers=[art_fired]
    - *Rule:* While your Dusk Haze is up and you hold 4 or more Wood buff stacks, ends the haze early, consumes all Wood buff stacks on you to heal 1.2 % of maximum health per stack (150 % of an 8 s stack's healing over time), and halves the linh lực cost of your next Dusk Haze.

### 4. Gear & Artifact Sets
- **Named `yq-cold-furnace`** — The Cold Furnace (Lãnh Lô) (G4, base `huong_lo`, el `moc`, fam `wood`) [unique, holder=diem_tu_to(MATCH)] | Mods: healing_pct +16; health_regen_inc_pct +30; stack_effect_pct +24 [moc, buff]; than_thuc_pct +5; linh_luc_pct +8
  - *Item Effect* **Unlit**: The Cold Furnace (Lãnh Lô): until it is lit the furnace gives only its modifiers. It lights itself the first time the holder's health falls to 40 % or below: for 10 s his healing over time is doubled, and he loses 10 % of his maximum health (waived while Haze Held All Night is active via dusk_no_lit_cost).
- **Named `yq-camellia-seed-pendant`** — Camellia Seed Pendant (Sơn Trà Bội) (G3, base `ngoc_boi`, el `moc`, fam `wood`) [unique, holder=diem_tu_to(MATCH)] | Mods: healing_pct +10; health_regen_inc_pct +20; linh_luc_pct +8
- **Named `yq-dusk-field-robe`** — Robe of the Dusk Field (Mộ Điền Bào) (G3, base `dao_bao`, el `tho`, fam `earth`) [unique, holder=diem_tu_to(MATCH)] | Mods: khi_huyet_pct +12; defense_pct +8; dan_doc_resist_pct +10
- **Artifact Sets (Active & Partial):**
  - **The Dusk Field (Mộ Điền Tam Bảo)** (`yq-dusk-field`, 3/3 — COMPLETE) | Equipped: `yq-cold-furnace, yq-camellia-seed-pendant, yq-dusk-field-robe`
    - *Unlocked (2pc):* healing_pct +6; khi_huyet_pct +6
    - *Unlocked (3pc):* none | Effect **Haze Held All Night (Yên Ngưng Chung Dạ)**: The Dusk Field (3 pieces): healing you would receive from your own arts while the Cold Furnace is unlit is stored in it instead, and the store fades by a twentieth each second; when the furnace lights, the store is restored to you at once, and lighting it costs you no health.
    - *Set Story:* The furnace he will not light, the seed she gave him and the robe of her grave. Diêm Tử Tô holds all three.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `moc` · **Targets (7):** 1 keystones, 6 notables
  - **KEYSTONE `6619` Sun and Rain (Nhật Vũ)**: health_regen_inc_pct +83.3; linh_luc_regen_inc_pct +31.2 | Effect **Sun and Rain (Nhật Vũ)**: Your health regeneration also restores linh lực, at half the amount (as a share of each pool). Closes: maximum linh lực -30 %. | **CLOSES (Downside):** maximum linh lực -30 %
  - `notable 5918` **Lingzhi Cap (Linh Chi)**: pill_effect_pct +4; breakthrough_chance +0.8
  - `notable 5922` **Fairy Ring (Tiên Khuẩn Hoàn)**: lifespan_pct +1.3; khi_van +0.8
  - `notable 5917` **Lingzhi Ring (Linh Chi Hoàn)**: pill_effect_pct +5; dan_doc_resist_pct +1.8
  - `notable 5595` **Spreading Canopy (Quảng Ấm)**: khi_huyet_pct +6.6; healing_pct +8
  - `notable 5597` **World Tree (Kiến Mộc)**: health_regen_pct +0.5; health_regen_inc_pct +10
  - `notable 5591` **Deep Roots (Thâm Căn)**: health_regen_pct +0.4; khi_huyet_pct +6.6
- **The Way:** canonical=`dan` · facet=`Hàn Đan (Cold Pill) / Y Đạo (Medicine)` · unlocked=`dan` · scripted=`none`
  - **Way `dan` (Đan Đạo — Cửu Chuyển):** Alchemy — the Nine Turnings. Combat pill belts, thriving spirit fields, thrown Cold/Poison/Fire pills, spirit cuisine, and cleansing medicine. (theme_stats: `alchemy_success, attack_pct, dan_doc_resist_pct, healing_pct, health_regen_pct, herb_growth_pct, khi_huyet_pct, pill_effect_pct, pill_quality_chance, status_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `35253.3` (Global Rank `#146`, Realm Pct `48.5%`, vs Realm Median `0.996x`) · combat_proven=`True` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`7` · mechanic_arts=`7` · roles=`counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, counters, debuff, effects, empower, guards, heal, qi_restore, states, statuses, steps`
- **Synergy & Coherence:** focal=`wood` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`11` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Wood · 5-layer synergy · 7 mechanic arts (7 roles) · 100% coherent · 48% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_detailed_thesis` (foundation): Detailed build thesis (note >=80 chars) [note=50/80 chars]; `lv9_combat_strong` (tactics): Strong combat payoff (realm_elo_pct >=65% OR elo_vs_median >=1.00 OR global_rank <=5) [realm_pct=48%, vs_med=0.996x, global=#146]

---

## #33 — Nhiếp Cô Tân (聶孤津) [`nhiep_co_tan`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 0) · Age 328y · Sex `M` · Tier `A` · CL `8` / BL `8`
- **Name Gloss:** The lone ford
- **Sect / Rank / Role:** Tùng Đào Cung (chinh/great; Palace of the Pine Waves) | Rank: truong_lao | Role: Master of the Coiled Root Hall (war, patrols, discipline); Cold Ford-born, the voice of the sect's old reach
- **Wants:** The Cold Ford back, by writ or without one, and the named heir's zither opened before the council while Đàm still sits.
- **Secret:** In 1172 he sent a patrol of six onto the river-mouth ice to map Thúy Vi's crossings for a winter war, without the head's leave. They never came back (N-thuy_vi-11). He let the sect list them as deserters rather than own the order, and one of them was Lộ Thu Hà's son. He also holds the letter Đàm wrote to Ngu Lam Sơn in 906 and never sent.
- **Authored Build Thesis (`build_note`):** Roots, a war Banner charge and a palm: a fighter who wants the foe to stay Composed.
- **Traits:** `personality`: Stubborn: status_resist_pct +6; escape_pct -2.4; Loyal: mission_income_pct +3.4; escape_pct -2.4; Warlike: status_resist_pct +6; cultivation_speed_pct -1 | `calling`: Strategist: escape_pct +1.2; cultivation_speed_pct -0.5 | `gained`: Grieving: cultivation_speed_pct -3.6; trigger: bereaved; Embittered: status_resist_pct +3; tam_ma_resist_pct -0.8; trigger: betrayed | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Robust (T2): Bone and body (căn cốt) gift. (can_cot +12; khi_huyet_pct +4) | `path`: Body-tempered: Has tempered flesh and bone as hard as the art; takes blows others die of. (khi_huyet_pct +6; defense_pct +4) | `coping`: Vow of vengeance: Copes by living for one revenge. (attack_pct +3)

### 2. Stats & Foundation
- **Archetype:** `the_tu` · **Root Elements:** moc:64, thuy:71 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:70, can_cot:78, than_hon:64, khi_van:52, dao_tam:74, mi_luc:50
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `pine-wave-true-canon`** — Pine Wave True Canon (Tùng Đào Chân Kinh) (Tier 3, Layer 11/15) | Passives/Bonuses: linh_luc_pct +16; khi_huyet_pct +12; lifespan_years +12; healing_pct +10; attack_pct +10 [moc]; attack_pct +8 [thuy]; stack_duration_pct +16 [moc, buff]; linh_luc_regen_inc_pct +12 | Unlocks: `second-spring, rooted-form, gathering-wave, ten-thousand-pines-answer, the-wave-comes-back`
  - *Tech Effect* **Answering Wave**: Pine Wave True Canon layer 4 passive art: each heal from your arts lays one Wood stack on the foe per 1 % of your health restored and gives you one Water stack.
- **AUX_1 `hundred-echo-palm-scripture`** — Hundred Echo Palm Scripture (Bách Hưởng Chưởng Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: linh_luc_pct +10; crit_chance_pct +4 [palm]; art_speed_pct +8 [palm]; crit_damage_pct +20 [palm]; attack_pct +6 [palm]; art_cost_pct -3 [physical] | Unlocks: `answering-palm, twin-shadow-fist, rolling-barrage-fist`
- **Unlocked Combat Arts (8 total):**
  - `second-spring` (Second Spring (Tái Xuân), from `tech:pine-wave-true-canon`) — `elem/wood` tags=[wood,heal,spring] cd=8s cost=0.05 c_art=0 c_heal=2.5 | Mechs: steps(2); counters=[spring,seed]; guards(1); triggers=[heal_restored,heal_restored]
    - *Rule:* Heals you when you are at 95 % health or less. Every heal from a healing art counts a Spring, and at 3 Springs your last art fires again at 40 % (once more per further 3), resetting the count. Fired with 6 Wood stacks, 2 Seeds or in Rooted Form it heals more and strikes; the firing after that, with 3 Springs or you at 40 % health or less, heals hugely, strikes for a great hit and fires your last art again in full.
  - `rooted-form` (Rooted Form (Cắm Rễ Thế), from `tech:pine-wave-true-canon`) — `elem/wood` tags=[wood,buff,stance,form] cd=6s cost=0.03 c_art=0 | Mechs: states=[rooted]; counters=[seed]; triggers=[art_fired,pulse,pulse]
    - *Rule:* Toggles Rooted Form: health regeneration, healing and damage reduction up, arts 20 % slower, and Thorn Rain is suppressed. Each pulse in the form puts 2 Poison stacks on the foe and plants a Seed, plus 2 more Poison for every 10 Wood stacks you hold.
  - `gathering-wave` (Gathering Wave (Tụ Ba), from `tech:pine-wave-true-canon`) — `elem/water` tags=[water,wave] cd=5s cost=0.04 c_art=0 | Mechs: empower(3); counters=[tide]; triggers=[art_fired,empowered]
    - *Rule:* Banks a wave (up to 4); your next art or basic hit that lands releases every banked wave as a free Water hit and heals you 2 % per wave. With 2 Tide and either the Deep Lake or 2 Slowed Time on the foe, or 3 Tide (spent) at 70 % health or less, the wave instead crests: it strikes at once for a big hit and banks a surge of two more waves.
  - `ten-thousand-pines-answer` (Ten Thousand Pines Answer (Vạn Tùng Ứng), from `tech:pine-wave-true-canon`) — `elem/wood` tags=[wood,wave,heal] cd=10s cost=0.045 c_art=0 c_heal=0.5 | Mechs: counters=[pines_window,pines_waves]; triggers=[art_fired,pulse,heal_restored,heal_restored]
    - *Rule:* Mends a little and opens an 8 s window: each heal you receive (up to once a pulse) sends a wave that lays 1 Wood debuff stack on the foe, restores 1.5 % linh lực and strikes as a free Physical hit (c 0.55 on the first wave, +10 % per wave).
  - `the-wave-comes-back` (The Wave Comes Back (Đào Hồi), from `tech:pine-wave-true-canon`) — `elem/water` tags=[water,wave,heal] cd=12s cost=0.05 c_art=0 | Mechs: counters=[wave_mark,wave_hits]; triggers=[art_fired,was_hit,was_hit,pulse,pulse,pulse,pulse]
    - *Rule:* Sets a 10 s return mark and counts each pulse you are struck while marked. When you drop below half health or the 10 s end, the wave returns and heals 4 % of your maximum health per counted blow (non-spatial return; share-scaled heal bounded by the 10 s mark).
  - `answering-palm` (Answering Palm (Ứng Hưởng Chưởng), from `tech:hundred-echo-palm-scripture`) — `phys/-` tags=[palm,echo] cd=3s cost=0.03 c_art=1.5 | Mechs: steps(2); counters=[echo]; triggers=[art_fired,art_fired,step_unlocked]
    - *Rule:* Every palm art you fire counts toward an echo; on the third your last art fires again at 60 % and the count resets. The palm itself falls plain, then as a Ringing Palm at 3.5 times, then as a Thousand Echo at 6 times that also repeats your last art whole, opened by echoes counted, three scripture arts within 2 s, a Slowed foe, four different arts in one pulse, or a Rolling Barrage Fist just fired.
  - `twin-shadow-fist` (Twin Shadow Fist (Song Ảnh Quyền), from `tech:hundred-echo-palm-scripture`) — `phys/-` tags=[fist,summon,shadow,palm] cd=8s cost=0.04 c_art=1.6 | Mechs: counters=[tempo]; triggers=[art_fired,crit,hit_landed]
    - *Rule:* A fist hit that calls a shadow double for 12 s, which strikes every 2.5 s. Each crit of your arts quickens the double by 12 % for 4 s (stacking), and each pulse the double lands a hit writes a Tempo for the Barrage Fist.
  - `rolling-barrage-fist` (Rolling Barrage Fist (Cổn Liên Quyền), from `tech:hundred-echo-palm-scripture`) — `phys/-` tags=[fist,quick,barrage,palm] cd=6s cost=0.04 c_art=0.9 | Mechs: steps(2); counters=[tempo]; charges=4; triggers=[art_fired,art_fired,crit]
    - *Rule:* Holds 4 charges of a quick fist hit; each firing adds 6 % crit for 4 s (stacking), crits shorten your other arts' timers, and every fist art you fire writes a Tempo (no cap). The fist falls plain, then as a Cascade at 4 times (4 Tempo), then as a Hundred-Fist Rain of four hits that each strike at 3 times (8 Tempo, three scripture arts within 2 s, or a foe Slowed 3 deep).

### 4. Gear & Artifact Sets
- **Named `td-coiled-root-banner`** — Banner of the Coiled Roots (Bàn Căn Kỳ) (G4, base `ky`, el `moc`, fam `wood`) [unique, holder=nhiep_co_tan(MATCH)] | Mods: art_speed_pct +14 [moc]; stack_effect_pct +26 [moc, debuff]; stack_duration_pct +30 [moc, debuff]; than_thuc_pct +4; khi_huyet_pct +10
  - *Item Effect* **Roots Under the Field**: Banner of the Coiled Roots: when the foe has been Composed for 2 s, it cannot evade for 1 s; once every 10 s.
- **Named `td-ford-governor-seal`** — Seal of the Cold Ford Governor (Hàn Tân Thủ Ấn) (G3, base `an`, el `moc`, fam `wood`) [unique, holder=nhiep_co_tan(MATCH)] | Mods: attack_pct +18 [moc]; defense_pct +8; linh_luc_pct +10; khi_huyet_pct +8
- **Named `td-ford-governor-coat`** — Coat of the Cold Ford Governor (Hàn Tân Thủ Giáp) (G3, base `giap`, el `moc`, fam `wood`) [unique, holder=nhiep_co_tan(MATCH)] | Mods: khi_huyet_pct +14; defense_pct +8; block_rating +14; resist_pct +100 [cold]
- **Artifact Sets (Active & Partial):**
  - **The Governor's Charge (Thủ Tân Song Bảo)** (`td-cold-ford-charge`, 2/3 — ACTIVE) | Equipped: `td-ford-governor-seal, td-ford-governor-coat` | Missing: `td-ford-governor-lantern`
    - *Unlocked (2pc):* defense_pct +8; khi_huyet_pct +8 | Effect **Hold the Quay**: The Governor's Charge (2 pieces): after 3 s Composed (no damaging/movement act or 3 s in a Composed stance), you take 12 % less damage and your Off-Guard/Bound roots last 1 s longer.
    - *Locked (3pc):* none | Effect **Light on the Quay**
    - *Set Story:* The seal and the lantern of the Cold Ford governor, made in 672. Nhiếp Cô Tân has the seal; the lantern was left on the quay at Hàn Tân in 905. He would give a great deal for it, and more for the war that would let him walk onto that quay and look. The governor's coat, made with them, came off Giáp Tùng Chi's body in Nhiếp's hands that day, so he wears two of the three; the Charge is whole only with the lantern from under the quay stones.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `moc` · **Targets (7):** 1 keystones, 6 notables
  - **KEYSTONE `9015` Strangling Vines (Đằng Triền)**: stack_effect_pct +120 [moc, debuff]; attack_pct +30 [moc] | Effect **Strangling Vines (Đằng Triền)**: Each time the foe reaches 5 Wood debuff stacks, it is Slowed Time for 1 s (once per 6 s). Closes: art speed -15 %. | **CLOSES (Downside):** art speed −15 % (`art_speed_pct` −15)
  - `notable 6169` **Pine Bark (Tùng Bì)**: can_cot +1.33; status_resist_pct +20 [poison]
  - `notable 6166` **Pine Strength (Tùng Lực)**: can_cot +1.66; khi_huyet_pct +5
  - `notable 6170` **Pine Needle Tea (Tùng Châm Trà)**: status_resist_pct +20 [poison]; health_regen_inc_pct +13.3
  - `notable 5780` **Creeping Vine (Mạn Đằng)**: status_duration_pct +10; attack_pct +8 [moc, over_time]
  - `notable 5784` **Binding Vine (Đằng La)**: status_duration_pct +12.5; curse_effect_pct +7.5
  - `notable 6252` **Thorn Hedge (Kinh Cức)**: block_rating +12; resist_pct +93 [physical] | Effect **Thorns (Đảo Thích)**: A blocked hit returns 30 % of the blocked amount to the attacker as physical damage, once per pulse.
- **The Way:** canonical=`si` · facet=`Nhất Niệm (One Thought) / Si Mê (Obsession)` · unlocked=`si` · scripted=`none`
  - **Way `si` (Si Đạo — Si):** Obsession — One Thought Above All. Single-tag devotion, resetting Infatuation stacks, heart-demon fueled madness, and a lifelong Peerless Art. (theme_stats: `art_speed_pct, attack_pct, crit_chance_pct, crit_damage_pct, khi_huyet_pct, ngo_tinh`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `73898.7` (Global Rank `#6`, Realm Pct `95.0%`, vs Realm Median `1.283x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`8` · mechanic_arts=`8` · roles=`companion_summon, counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, charges, counters, debuff, effects, empower, guards, heal, qi_restore, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`wood` (5 layers) · enabler_layers=`5` · coherence=`93.3%` (`14` matched / `1` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Wood · 5-layer synergy · 8 mechanic arts (8 roles) · 93% coherent · 95% realm Elo
- **Dead Scoped Mods:** `tech:pine-wave-true-canon:stack_duration_pct['moc', 'buff']`
- **Next Build Level Gaps (blocking BL9):** `lv9_set_or_keystone_apex` (gear): Complete Artifact Set (full_sets >=1) OR Apex Keystone Web (keystones >=3 & tree.targets >=10) [full_sets=0/1 (active=1), ks=1/3 & targets=7/10]; `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=7/7, keystones=1, aux=1]

---

## #34 — Dụ Tĩnh Lưu (喻靜流) [`du_tinh_luu`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 1) · Age 510y · Sex `F` · Tier `A` · CL `7` / BL `8`
- **Name Gloss:** The still current
- **Sect / Rank / Role:** Tùng Đào Cung (chinh/great; Palace of the Pine Waves) | Rank: truong_lao | Role: Mistress of the River Hall at Đào Thanh Thành: the dikes, the tolls and the river vassals; the swing vote of the palace
- **Wants:** A dike from Đào Thanh Thành to the river's last bend that no flood can top, and no head who would ever have to choose which bank drowns.
- **Secret:** Hề Tùng Ba told her on his deathbed in 840 that in 700 he opened the River Hall's sluice array to save Đào Thanh Thành's quays and sent the flood onto the abbey's bank. She has run his hall for 360 years so that no one else will make that choice, and she has never told the abbey's children.
- **Authored Build Thesis (`build_note`):** The river: deep linh lực, a lamp that pays for her Water arts, and a ring that sends every ninth wave back.
- **Traits:** `personality`: Patient: cultivation_speed_pct +1; travel_speed_pct -8; Pragmatic: mission_income_pct +3.4; cultivation_speed_pct -1; Reclusive: stealth +1.6; travel_speed_pct -8 | `calling`: Steward: mission_income_pct +1.7; travel_speed_pct -4 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Temple-raised: Grew up in a monastery or shrine; rites and fasting are second nature. (tam_ma_resist_pct +6) | `talent`: Unshaken (T2): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +12; tam_ma_resist_pct +6); Blessed (T2): Fortune (khí vận) gift; tier 3 overlaps v1 Heaven-favoured and replaces it for new records. (khi_van +12; co_duyen_pct +6) | `lifestyle`: Chronicler: Keeps records of the world's affairs; knows every lineage. (than_thuc_pct +2)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** moc:74, thuy:80 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:74, can_cot:62, than_hon:70, khi_van:68, dao_tam:80, mi_luc:48
- **Skills:** tran_phap:5

### 3. Techniques & Unlocked Combat Arts
- **MAIN `pine-wave-true-canon`** — Pine Wave True Canon (Tùng Đào Chân Kinh) (Tier 3, Layer 12/15) | Passives/Bonuses: linh_luc_pct +16; khi_huyet_pct +12; lifespan_years +12; healing_pct +10; attack_pct +10 [moc]; attack_pct +8 [thuy]; stack_duration_pct +16 [moc, buff]; linh_luc_regen_inc_pct +12 | Unlocks: `second-spring, rooted-form, gathering-wave, ten-thousand-pines-answer, the-wave-comes-back`
  - *Tech Effect* **Answering Wave**: Pine Wave True Canon layer 4 passive art: each heal from your arts lays one Wood stack on the foe per 1 % of your health restored and gives you one Water stack.
- **AUX_1 `returning-wake-verse`** — Returning Wake Verse (Hồi Lưu Thi) (Tier 0, Layer 6/6) | Passives/Bonuses: art_speed_pct +9 [thuy]; attack_pct +3 [thuy]; crit_damage_pct +10 [thuy] | Unlocks: `backwash-seal`
- **Unlocked Combat Arts (6 total):**
  - `second-spring` (Second Spring (Tái Xuân), from `tech:pine-wave-true-canon`) — `elem/wood` tags=[wood,heal,spring] cd=8s cost=0.05 c_art=0 c_heal=2.5 | Mechs: steps(2); counters=[spring,seed]; guards(1); triggers=[heal_restored,heal_restored]
    - *Rule:* Heals you when you are at 95 % health or less. Every heal from a healing art counts a Spring, and at 3 Springs your last art fires again at 40 % (once more per further 3), resetting the count. Fired with 6 Wood stacks, 2 Seeds or in Rooted Form it heals more and strikes; the firing after that, with 3 Springs or you at 40 % health or less, heals hugely, strikes for a great hit and fires your last art again in full.
  - `rooted-form` (Rooted Form (Cắm Rễ Thế), from `tech:pine-wave-true-canon`) — `elem/wood` tags=[wood,buff,stance,form] cd=6s cost=0.03 c_art=0 | Mechs: states=[rooted]; counters=[seed]; triggers=[art_fired,pulse,pulse]
    - *Rule:* Toggles Rooted Form: health regeneration, healing and damage reduction up, arts 20 % slower, and Thorn Rain is suppressed. Each pulse in the form puts 2 Poison stacks on the foe and plants a Seed, plus 2 more Poison for every 10 Wood stacks you hold.
  - `gathering-wave` (Gathering Wave (Tụ Ba), from `tech:pine-wave-true-canon`) — `elem/water` tags=[water,wave] cd=5s cost=0.04 c_art=0 | Mechs: empower(3); counters=[tide]; triggers=[art_fired,empowered]
    - *Rule:* Banks a wave (up to 4); your next art or basic hit that lands releases every banked wave as a free Water hit and heals you 2 % per wave. With 2 Tide and either the Deep Lake or 2 Slowed Time on the foe, or 3 Tide (spent) at 70 % health or less, the wave instead crests: it strikes at once for a big hit and banks a surge of two more waves.
  - `ten-thousand-pines-answer` (Ten Thousand Pines Answer (Vạn Tùng Ứng), from `tech:pine-wave-true-canon`) — `elem/wood` tags=[wood,wave,heal] cd=10s cost=0.045 c_art=0 c_heal=0.5 | Mechs: counters=[pines_window,pines_waves]; triggers=[art_fired,pulse,heal_restored,heal_restored]
    - *Rule:* Mends a little and opens an 8 s window: each heal you receive (up to once a pulse) sends a wave that lays 1 Wood debuff stack on the foe, restores 1.5 % linh lực and strikes as a free Physical hit (c 0.55 on the first wave, +10 % per wave).
  - `the-wave-comes-back` (The Wave Comes Back (Đào Hồi), from `tech:pine-wave-true-canon`) — `elem/water` tags=[water,wave,heal] cd=12s cost=0.05 c_art=0 | Mechs: counters=[wave_mark,wave_hits]; triggers=[art_fired,was_hit,was_hit,pulse,pulse,pulse,pulse]
    - *Rule:* Sets a 10 s return mark and counts each pulse you are struck while marked. When you drop below half health or the 10 s end, the wave returns and heals 4 % of your maximum health per counted blow (non-spatial return; share-scaled heal bounded by the 10 s mark).
  - `backwash-seal` (Backwash Seal (Hồi Lưu Ấn), from `tech:returning-wake-verse`) — `elem/water` tags=[seal,water,quick] cd=2s cost=0.03 c_art=1.4 | Mechs: counters=[backwash]; triggers=[art_fired,art_fired]
    - *Rule:* Every 3rd Water art you fire is followed by a backwash: the same art strikes again at half power and returns 2 % of your linh lực. Heavy arts make the best echoes.

### 4. Gear & Artifact Sets
- **Named `td-still-water-lamp`** — Lamp of Still Water (Tĩnh Thủy Đăng) (G4, base `dang`, el `thuy`, fam `water`) [unique, holder=du_tinh_luu(MATCH)] | Mods: linh_luc_regen_inc_pct +22; linh_luc_pct +14; stack_effect_pct +18 [thuy, buff]; soul_res_pct +6; than_thuc_pct +4
  - *Item Effect* **Abbey's Still Water**: Lamp of Still Water: the first Water art you cast in each 10 s costs no linh lực.
- **Named `td-nine-bend-ring`** — Ring of the Nine Bends (Cửu Khúc Hoàn) (G3, base `nhan`, el `thuy`, fam `water`) [unique, holder=du_tinh_luu(MATCH)] | Mods: attack_pct +16 [thuy]; art_speed_pct +8 [thuy]; status_duration_pct +12 [curse]; khi_huyet_pct +8
  - *Item Effect* **The Ninth Bend**: Ring of the Nine Bends: every ninth Water art you cast bends back and strikes again at half strength.
- **Named `td-drowned-abbey-habit`** — Habit of the Drowned Abbey (Tĩnh Thủy Đạo Y) (G4, base `dao_bao`, el `thuy`, fam `water`) [unique, holder=du_tinh_luu(MATCH)] | Mods: linh_luc_pct +12; defense_pct +10; linh_luc_regen_inc_pct +16; healing_taken_pct +10
- **Artifact Sets (Active & Partial):**
  - **Relics of Still Water (Tĩnh Thủy Tam Di)** (`td-still-water-relics`, 3/3 — COMPLETE) | Equipped: `td-still-water-lamp, td-drowned-abbey-habit, td-nine-bend-ring`
    - *Unlocked (2pc):* linh_luc_regen_inc_pct +10; linh_luc_pct +6
    - *Unlocked (3pc):* none | Effect **The River Keeps Its Bed**: Relics of Still Water, full set: each Water art the Lamp makes free counts twice toward the Ring's ninth bend, and when the ninth wave bends back it also heals you for 3 % of your maximum linh lực.
    - *Set Story:* The abbey's lamp, her mother's habit and the River Hall's ring: two relics of the flood of 700 and the hand of the man who sent it. Dụ Tĩnh Lưu wears all three, and only she knows why that is a penance.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `thuy` · **Targets (8):** 1 keystones, 7 notables
  - **KEYSTONE `9013` Water Begets Wood (Thủy Sinh Mộc)**: health_regen_pct +2.52; linh_luc_pct +25 | Effect **Water Begets Wood (Thủy Sinh Mộc)**: Your Water buff stacks also count as Wood buff stacks. Closes: Earth arts you slot deal 50 % less. | **CLOSES (Downside):** arts of Earth (Thổ) you slot deal 50 % less
  - `notable 6169` **Pine Bark (Tùng Bì)**: can_cot +1.33; status_resist_pct +20 [poison]
  - `notable 6166` **Pine Strength (Tùng Lực)**: can_cot +1.66; khi_huyet_pct +5
  - `notable 6170` **Pine Needle Tea (Tùng Châm Trà)**: status_resist_pct +20 [poison]; health_regen_inc_pct +13.3
  - `notable 4907` **Deep Pearl (Thâm Châu)**: linh_luc_pct +4; reserve_eff_pct +5
  - `notable 4910` **Heavy Water (Trọng Thủy)**: reserve_eff_pct +5; khi_huyet_pct +6.6
  - `notable 4912` **Black Abyss (Huyền Uyên)**: linh_luc_pct +5; linh_luc_regen_inc_pct +3.7
  - `notable 5351` **Timely Rain (Thời Vũ)**: healing_pct +8; health_regen_inc_pct +13.3
- **The Way:** canonical=`thuy` · facet=`Giang Hà (Rivers) / Uyên (the Depths)` · unlocked=`thuy` · scripted=`none`
  - **Way `thuy` (Thủy Đạo — Nhược Thủy):** Water — Like Water. Deep linh lực pools, art-chain flows, 12-second tidal waves, monsoon healing, and river travel. (theme_stats: `art_cost_pct, art_speed_pct, attack_pct, escape_pct, healing_pct, health_regen_inc_pct, health_regen_pct, linh_luc_pct, linh_luc_regen_inc_pct, linh_luc_regen_pct, stack_effect_pct, travel_speed_pct, ward_efficiency_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `62782.7` (Global Rank `#15`, Realm Pct `75.0%`, vs Realm Median `1.090x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`6` · mechanic_arts=`6` · roles=`counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, counters, debuff, effects, empower, guards, heal, qi_restore, states, steps`
- **Synergy & Coherence:** focal=`water` (5 layers) · enabler_layers=`5` · coherence=`90.0%` (`9` matched / `1` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Water · 5-layer synergy · 6 mechanic arts (7 roles) · 90% coherent · 75% realm Elo
- **Dead Scoped Mods:** `item:td-nine-bend-ring:status_duration_pct['curse']`
- **Next Build Level Gaps (blocking BL9):** `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=8/7, keystones=1, aux=1]; `lv9_interactive_loop` (techniques): Deep interactive loop ((arts >=7 OR (arts >=6 & ward/reserve >=1)), combat_roles >=5, distinct_mechanics >=6) [arts=6 (wards+res=0), roles=7/5, dmech=10/6]

---

## #35 — Tô Vãn Chiếu (蘇晚照) [`to_van_chieu`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 0) · Age 310y · Sex `F` · Tier `A` · CL `8` / BL `8`
- **Name Gloss:** Vãn chiếu is the glow of the evening sun
- **Sect / Rank / Role:** Lạc Hà Tông (trung/great; Sect of the Drifting Sunset Clouds) | Rank: tong_chu | Role: Head of Lạc Hà Tông; the merchant who moved the sect up the mountain
- **Wants:** To pay Phan Vật Hoa back before the term ends in 1209 and get the founder's ring out of Thiên Bảo Trai's vault before anyone learns it was there. Her way is thirty outer disciples' contracts, sold to the studio in one lot over and above the spring's placements; she has told Hách Ánh Hà that the list is the list, and has not struck her own kin off it. After that, to see Tử Điện wake, which means bringing its twin home from the poisoned plain.
- **Secret:** She pledged the Lone Duck Ring, the key to the sect's treasury, as surety for the loan. And she knew of the carved gallery under Vân Kiều before she proposed the move, because Quách Tiếp Vân told her in 1176. The Deep Vein Scripture she reads there alone was as much the reason for the move as the maples.
- **Authored Build Thesis (`build_note`):** A long-fight caster: the cloud stacks Earth, the glow deepens, and a rain of bought blades finishes what the cloud has weighed.
- **Traits:** `personality`: Callous: tam_ma_resist_pct +1.6; healing_pct -4.8; Pragmatic: mission_income_pct +3.4; cultivation_speed_pct -1; Diligent: mission_income_pct +3.4; healing_taken_pct -4.8 | `calling`: Merchant: travel_speed_pct +4; tam_ma_resist_pct -0.8 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Merchant's child: Raised behind a counter; counts in their sleep. (mission_income_pct +8) | `talent`: Brilliant (T2): Comprehension (ngộ tính) gift. (ngo_tinh +12; cultivation_speed_pct +3); Comely (T1): Charm (mị lực) gift. (mi_luc +6) | `path`: Flawless foundation: Built every stage without a crack; slow and sure. (breakthrough_chance +3; linh_luc_pct +4) | `lifestyle`: Collector: Hoards rare treasures, manuals or curios; will trade a favour for one. (co_duyen_pct +3)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** tho:80, moc:60, kim:52 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:74, can_cot:62, than_hon:68, khi_van:70, dao_tam:70, mi_luc:80
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `sunset-cloud-canon`** — Drifting Sunset Cloud True Canon (Lạc Hà Chân Kinh) (Tier 3, Layer 11/15) | Passives/Bonuses: khi_huyet_pct +12; defense_pct +12; tam_ma_resist_pct +10; khi_huyet_pct +6.6; health_regen_inc_pct +13.3; dao_tam +1.33; breakthrough_chance +0.8; stack_effect_pct +14 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; attack_pct +8 [tho]; linh_luc_regen_inc_pct +14 | Unlocks: `the-sunset-clouds-fly-with-the-lone-duck, sinking-weight, second-spring, last-light-on-the-field`
  - *Tech Effect* **The Glow Deepens (Hà Thâm)**: Drifting Sunset Cloud True Canon (passive art, layer 3, authored wish d3): your glow clock is the fight's time plus 1.5 s per damaging blow taken this fight (approximating 1 s per 2 % max health lost to blows; healing never lowers it). For every 6 s on your glow clock, your Earth arts deal 4 % more damage, with no cap.
- **AUX_1 `hundred-blades-canon`** — Hundred-Blades Canon (Bách Nhận Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: linh_luc_pct +12; damage_more +3 [kim]; stack_duration_pct +10 [kim]; status_duration_pct +15 [curse]; crit_chance_pct +4 [kim]; art_speed_pct +7 [kim] | Unlocks: `needle-rain, flying-blade-retinue, sundering-wedge`
- **AUX_2 `deep-vein-scripture`** — Deep Vein Scripture (Thâm Mạch Kinh) (Tier 3, Layer 4/15) | Passives/Bonuses: linh_luc_pct +15; lifespan_years +10; tam_ma_resist_pct +10; art_cost_health_pct +30; stack_effect_pct +16 [tho]; stack_duration_pct +20 [tho]; damage_more +2 [tho]; leech_health_pct +10; healing_pct +4 | Unlocks: `quarry-offering, stone-warden-call, millstone-palm`
- **Unlocked Combat Arts (10 total):**
  - `the-sunset-clouds-fly-with-the-lone-duck` (The Sunset Clouds Fly with the Lone Duck (Lạc Hà Cô Vụ Tề Phi), from `tech:sunset-cloud-canon`) — `elem/earth` tags=[earth,formation] cd=4s cost=0.05 c_art=0 | Mechs: states=[sunset-cloud]; counters=[sunset_cloud,glow_clock]; guards(1); triggers=[art_fired,art_fired,pulse,pulse,pulse,pulse,pulse,was_hit]
    - *Rule:* Raises a glowing cloud (a Field) for 10 s (enters the Sunset Cloud Field stance if you hold no other stance, so it never overwrites Mountain Stance). Each second while the cloud stands, the foe gains 1 Earth stack (10 s) and you heal 1 % of your health; at 5 or more Earth stacks on the foe, it also takes 1 Slowed Time (2 s). Also keeps your glow clock: +1 s each second of the fight plus +1.5 s per damaging blow taken (never wound back by healing).
  - `sinking-weight` (Sinking Weight (Trầm Trọng Ấn), from `tech:sunset-cloud-canon`) — `elem/earth` tags=[earth,seal,weight] cd=6s cost=0.06 c_art=2.6 | Mechs: debuff=3stk/6s; steps(2); triggers=[step_unlocked]
    - *Rule:* An Earth seal that lays 3 Earth stacks on the foe. Fired again it spends 6 of them for a heavier hit and 2 Slowed Time (or opens on 4 Strata), then spends 9 for a 3.5 times hit, 3 more Slowed Time and a 2 s delay on every foe art (or opens in Mountain Stance, or on a foe already Slowed 4 deep).
  - `second-spring` (Second Spring (Tái Xuân), from `tech:sunset-cloud-canon`) — `elem/wood` tags=[wood,heal,spring] cd=8s cost=0.05 c_art=0 c_heal=2.5 | Mechs: steps(2); counters=[spring,seed]; guards(1); triggers=[heal_restored,heal_restored]
    - *Rule:* Heals you when you are at 95 % health or less. Every heal from a healing art counts a Spring, and at 3 Springs your last art fires again at 40 % (once more per further 3), resetting the count. Fired with 6 Wood stacks, 2 Seeds or in Rooted Form it heals more and strikes; the firing after that, with 3 Springs or you at 40 % health or less, heals hugely, strikes for a great hit and fires your last art again in full.
  - `last-light-on-the-field` (Last Light on the Field (Tàn Chiếu Điền), from `tech:sunset-cloud-canon`) — `phys/earth` tags=[earth,heavy] cd=7s cost=0.06 c_art=1.8 | Mechs: counters=[glow_clock]; guards(1); triggers=[art_fired]
    - *Rule:* Calls the cloud down on the foe. Cannot fire until 10 s on your glow clock (or fight time), unless the foe carries 10 or more Earth stacks. Consumes all Earth debuff stacks on the foe and deals 12 % more Earth damage per stack consumed, with no cap.
  - `needle-rain` (Needle Rain (Châm Vũ), from `tech:hundred-blades-canon`) — `phys/metal` tags=[metal,needle,split] cd=8s cost=0.05 c_art=0.35 | Mechs: statuses=[bleed(4s)]; split=[0.2, 0.2, 0.2, 0.2, 0.2, 0.2]; triggers=[crit]
    - *Rule:* Throws 6 needles of a fifth of the hit each, and every needle rolls its own crit and lays Bleed. Each crit needle also lays a Metal debuff stack (+1.8 % Physical damage taken) for 8 s.
  - `flying-blade-retinue` (Flying Blade Retinue (Phi Nhận Trận), from `tech:hundred-blades-canon`) — `phys/metal` tags=[metal,sword,summon] cd=9s cost=0.06 c_art=0.6 | Mechs: empower(2); triggers=[art_fired,hit_landed]
    - *Rule:* Sends a flying sword that strikes every 2 s for 12 s; each firing adds another, with no cap on how many fly, and every blade hit lays a Metal debuff stack on the foe for 6 s. With 4 Metal stacks on the foe it breaks up to 12 of them, each 3 broken launching one more blade, and the firing hits 3 times as hard; the same blow lands without breaking if the foe is Sundered twice and you fired another art of this canon within 4 s or hold 8 Metal buff stacks.
  - `sundering-wedge` (Sundering Wedge (Liệt Thạch Tiết), from `tech:hundred-blades-canon`) — `phys/metal` tags=[metal,seal,curse,wedge] cd=5s cost=0.04 c_art=0.45 | Mechs: steps(2); statuses=[sundered(9s)]
    - *Rule:* A Physical hit that lays 2 Sundered (-150 resistance points a stack, up to 3) for 6 s. Fired into a foe already at 2 Sundered, or with another art of this canon fired that pulse, it cracks them open: 2.5 times the force and Exposed for 3 pulses. The firing after that, with the foe at 2 Sundered and either 6 Metal stacks on it or another canon art fired that pulse, breaks up to 12 stacks (each 3 broken a free 0.6 hit) for 4 times the force and Exposed again.
  - `quarry-offering` (Quarry Offering (Thạch Tế), from `tech:deep-vein-scripture`) — `elem/earth` tags=[earth,heavy,offering] cd=5s cost=0.08 c_art=0.8 | Mechs: buff=2stk/10s; steps(2); hp_cost=0.07; triggers=[art_fired,always,step_unlocked,step_unlocked]
    - *Rule:* Costs 7 % of your health as well as linh lực, gives 8 Earth stacks for 15 s, and every 5 Earth stacks you hold make your Earth hits deal 3 % more (no cap). Fired again with 8 stacks it spends 8 for a 1.8 times hit and heals 5 %; then with 14 stacks and either 3 deep-vein arts in 8 s or under 40 % health it spends 14 for a 4.5 times Sundering hit and heals 10 %.
  - `stone-warden-call` (Stone Warden Call (Thạch Vệ Triệu), from `tech:deep-vein-scripture`) — `elem/earth` tags=[earth,summon,cairn] cd=9s cost=0.08 c_art=0.8 | Mechs: steps(2); triggers=[art_fired,always,step_unlocked,step_unlocked]
    - *Rule:* Raises a stone warden for 14 s that strikes for 0.7 Physical every 3 s, 8 % faster per 3 Earth stacks you hold. Fired again with 6 Earth stacks it spends 6 for a second warden; then with 12 stacks and either 3 deep-vein arts in 10 s, under half health or a Slowed foe it spends 12 for two fast wardens and a 4 times slam.
  - `millstone-palm` (Millstone Palm (Ma Thạch Chưởng), from `tech:deep-vein-scripture`) — `elem/earth` tags=[earth,palm,millstone,quick] cd=6s cost=0.07 c_art=0.6 | Mechs: debuff=2stk/6s; statuses=[bleed(s)]; convert=phys(50%); triggers=[hit_landed]
    - *Rule:* Half of this Earth hit lands as Physical, meeting body defences instead, and it lays 2 Earth stacks and a Bleed. Every 4 Earth stacks on the foe grind a further Bleed into it on each landing.

### 4. Gear & Artifact Sets
- **Named `lh-tu-dien`** — Tử Điện, Purple Lightning (Tử Điện Kiếm) (G4, base `phi_kiem`, el `loi`, fam `thunder`) [unique, holder=to_van_chieu(MATCH)] | Mods: attack_pct +20 [lightning]; crit_chance_pct +10 [lightning]; art_speed_pct +12 [lightning]; pierce_pct +10
  - *Item Effect* **The Lightning Sleeps**: Tử Điện, Purple Lightning: without Thunder, the sword's lightning modifiers sleep and it strikes as a plain pierce sword. Every fourth Lightning art hit you land forks into a bonus Lightning hit (c 0.7) on the foe; if both Twin Swords are held together (Lightning and Frost), every fourth non-Lightning sword art hit wakes a half-strength fork (c 0.35 Lightning).
- **Named `lh-sunset-cloud-seal`** — Sunset Cloud Seal (Lạc Hà Ấn) (G4, base `an`, el `tho`, fam `earth`) [unique, holder=to_van_chieu(MATCH)] | Mods: attack_pct +22 [tho]; stack_effect_pct +34 [tho, debuff]; stack_duration_pct +36 [tho, debuff]; than_thuc_pct +3
- **Named `lh-sunset-cloud-robe`** — Robe of the Drifting Glow (Lạc Hà Bào) (G4, base `dao_bao`, el `tho`, fam `earth`) [unique, holder=to_van_chieu(MATCH)] | Mods: khi_huyet_pct +14; health_regen_inc_pct +30; stack_effect_pct +20 [moc, buff]; resist_pct +150 [physical]; than_thuc_pct +4
  - *Item Effect* **Colour of the Hour**: Robe of the Drifting Glow: from the 20th second of a fight, your health regeneration and healing are 15 % stronger, and stronger again by 15 % (+30 % total) from the 40th second.
- **Artifact Sets (Active & Partial):**
  - **Twin Swords of the Armoury (Võ Khố Song Kiếm)** (`lh-armoury-twins`, 1/2 — PARTIAL) | Equipped: `lh-tu-dien` | Missing: `lh-thanh-suong`
    - *Locked (2pc):* crit_chance_pct +6; pierce_pct +8 | Effect **Lightning and Frost (Tử Điện Thanh Sương)**
    - *Set Story:* Forged by Thiệu Song Phong in 360 (C083) and parted at Chiết Kích Nguyên in 803 (C159). Held together, either sword would wake for a head with no Thunder and no Ice. This is why Tô Vãn Chiếu wants Thanh Sương back, and why Cảnh Trường Thiên is afraid she will ask him to fetch it.
  - **Sunset Regalia (Lạc Hà Tam Bảo)** (`lh-sunset-regalia`, 2/3 — ACTIVE) | Equipped: `lh-sunset-cloud-seal, lh-sunset-cloud-robe` | Missing: `lh-lone-duck-ring`
    - *Unlocked (2pc):* stack_effect_pct +14 [tho, debuff]; health_regen_inc_pct +14
    - *Locked (3pc):* none | Effect **The Sky Goes One Colour (Nhất Sắc Thiên)**
    - *Set Story:* The founder held all three. In 1179 Tô Vãn Chiếu pledged the Lone Duck Ring to Phan Vật Hoa for the loan that built the Cloud Bridge. The Regalia will be whole again when the loan is paid. The sect believes the ring is in the treasury vault.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `tho` · **Targets (7):** 1 keystones, 6 notables
  - **KEYSTONE `9012` Hundred Refinements (Bách Luyện)**: artifact_power_pct +23; crit_damage_pct +66.6 | Effect **Hundred Refinements (Bách Luyện)**: Half your artifact power also counts as attack. Closes: art speed -20 %. | **CLOSES (Downside):** art speed −20 % (`art_speed_pct` −20)
  - `notable 707` **Solid Ground (Kiên Địa)**: dao_tam +1.33; khi_huyet_pct +6.6
  - `notable 3432` **Gate of Faith (Tín Môn)**: breakthrough_chance +0.8; dao_tam +1.33
  - `notable 3449` **Blessed Basin (Phúc Địa)**: khi_huyet_pct +6.6; health_regen_inc_pct +13.3
  - `notable 3860` **Spirit Coin (Linh Tiền)**: refining_success +2; co_duyen_pct +13.3
  - `notable 4296` **Buried Vault (Kim Tàng Khố)**: co_duyen_pct +16.6; breakthrough_chance +0.6
  - `notable 4270` **Sword Rainbow (Kiếm Hồng)**: crit_chance_pct +6 [sword]; attack_pct +6 [sword]
- **The Way:** canonical=`ky_go` · facet=`Khí Tử (Sacrifice: Give Up to Gain)` · unlocked=`ky_go` · scripted=`none`
  - **Way `ky_go` (Kỳ Đạo — Nhất Cục Thiên Hạ):** Go — the World in One Game. Sequenced Opening Book bursts, reactive Answer Move foresight, strategic art sacrifices, feint punishes, and endgame counting. (theme_stats: `art_cost_pct, art_speed_pct, attack_pct, crit_damage_pct, defense_pct, khi_huyet_pct, ngo_tinh, tam_ma_resist_pct, than_thuc_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `57663.7` (Global Rank `#24`, Realm Pct `52.5%`, vs Realm Median `1.001x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`10` · mechanic_arts=`10` · roles=`companion_summon, counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, convert, counters, debuff, effects, empower, guards, heal, hp_cost, split, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`earth` (5 layers) · enabler_layers=`4` · coherence=`81.0%` (`17` matched / `4` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Earth · 5-layer synergy · 10 mechanic arts (8 roles) · 81% coherent · 52% realm Elo
- **Dead Scoped Mods:** `item:lh-tu-dien:attack_pct['lightning']; item:lh-tu-dien:crit_chance_pct['lightning']; item:lh-tu-dien:art_speed_pct['lightning']; item:lh-sunset-cloud-robe:stack_effect_pct['moc', 'buff']`
- **Next Build Level Gaps (blocking BL9):** `lv9_set_or_keystone_apex` (gear): Complete Artifact Set (full_sets >=1) OR Apex Keystone Web (keystones >=3 & tree.targets >=10) [full_sets=0/1 (active=1), ks=1/3 & targets=7/10]; `lv9_tight_synergy` (gear): Tight tag synergy (synergy_coherence >=0.85 AND scoped_mods_dead <=2) [coherence=81%, dead=4/2]

---

## #36 — Thẩm Trọng Bình (沈重平) [`tham_trung_binh`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 1) · Age 480y · Sex `M` · Tier `B` · CL `6` / BL `8`
- **Name Gloss:** Heavy and level balance
- **Sect / Rank / Role:** Thiên Xu Tông (trung/great; Sect of the Heavenly Pivot) | Rank: truong_lao | Role: Senior Judge of Thiên Quyền Hall; second voice of the Bridge Court at Thạch Kiều Thành
- **Wants:** To restore the unbroken wall between the Seal and the Weight before another crisis tempts a head to cross it.
- **Secret:** He suspects Trọng Khắc Kỷ of taking Lạc Hà silver on river-toll cases and has begun quietly auditing old dockets to protect Từ Tri Tiết before springing the trap.
- **Authored Build Thesis (`build_note`):** Senior Bridge Court judge: weighs every strike and counter-seals aggression with Nine Seal Ledger.
- **Traits:** `personality`: Just: tam_ma_resist_pct +1.6; stealth -1.6; Cautious: evade_pct +1.6; khi_huyet_pct -4; Patient: cultivation_speed_pct +1; travel_speed_pct -8 | `calling`: Diplomat: mi_luc +1.2; khi_huyet_pct -2 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Merchant's child: Raised behind a counter; counts in their sleep. (mission_income_pct +8) | `talent`: Unshaken (T2): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +12; tam_ma_resist_pct +6); Quick-minded (T1): Comprehension (ngộ tính) gift. (ngo_tinh +6) | `path`: Array mind: Sees the world as lines and nodes; lays arrays without thinking. (formation_power_pct +8) | `lifestyle`: Tea master: Keeps a tea ritual; spirit teas calm the mind. (tam_ma_resist_pct +3)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** tho:84, kim:82 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:84, can_cot:70, than_hon:84, khi_van:62, dao_tam:86, mi_luc:66
- **Skills:** phu_luc:7

### 3. Techniques & Unlocked Combat Arts
- **MAIN `heavenly-pivot-true-canon`** — Heavenly Pivot True Canon (Thiên Xu Chân Kinh) (Tier 3, Layer 12/15) | Passives/Bonuses: defense_pct +12; than_thuc_pct +12; tam_ma_resist_pct +10; stack_effect_pct +16 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; attack_pct +8 [kim]; damage_more +3 [kim]; linh_luc_regen_inc_pct +16 | Unlocks: `the-pivot-does-not-turn, mountain-stance, weigh-the-heart, north-star-writ, stone-warden-call`
  - *Tech Effect* **The Pole Draws from the Vein (Xu Cực Dẫn Mạch)**: Heavenly Pivot True Canon, a passive art from layer 4 (authored wish d8): while you are Composed, you regain 0.2 % of your maximum linh lực each second for every 3 Earth stacks (Weights) on the foe, rounded down, with no cap.
- **AUX_1 `nine-seal-ledger`** — Nine Seal Ledger (Cửu Ấn Lục) (Tier 3, Layer 13/15) | Passives/Bonuses: than_thuc_pct +12; linh_luc_pct +15; tam_ma_resist_pct +10; attack_pct +12 [seal]; art_speed_pct +12 [seal]; art_cost_pct -9 [seal]; status_duration_pct +20 [curse]; crit_damage_pct +27 [seal]; x_soul +6 [seal] | Unlocks: `ambush-talisman, frozen-hour-seal, branding-seal`
- **AUX_2 `deep-vein-scripture`** — Deep Vein Scripture (Thâm Mạch Kinh) (Tier 3, Layer 11/15) | Passives/Bonuses: linh_luc_pct +15; lifespan_years +10; tam_ma_resist_pct +10; art_cost_health_pct +30; stack_effect_pct +16 [tho]; stack_duration_pct +20 [tho]; damage_more +2 [tho]; leech_health_pct +10; healing_pct +4 | Unlocks: `quarry-offering, stone-warden-call, millstone-palm, aftershock-slam`
- **Unlocked Combat Arts (12 total):**
  - `the-pivot-does-not-turn` (The Pivot Does Not Turn (Xu Bất Chuyển), from `tech:heavenly-pivot-true-canon`) — `elem/earth` tags=[earth,formation] cd=4s cost=0.03 c_art=0 | Mechs: counters=[pivot,pivot_half]; triggers=[art_fired,pulse,hit_landed,always,art_fired,art_fired,art_fired,art_fired,art_fired]
    - *Rule:* A still stance, held as a self-state (it takes no stance slot, so it lives beside Mountain Stance). Once raised it stays for the fight: while you are Composed, the foe gains 1 Earth stack (a Weight) for 10 s every 2 s, and each hit of your companions and summons lays 1 more (once a second: the flying edges orbiting the fixed point); your Metal arts deal 4 % more for each Earth stack on the foe, with no cap. Firing a movement art ends it, and the foe keeps only half of its Earth stacks (rounded down, laid again for 10 s). Each firing counts as a formation art.
  - `mountain-stance` (Mountain Stance (Trấn Sơn Thế), from `tech:heavenly-pivot-true-canon`) — `elem/earth` tags=[earth,stance,mountain] cd=4s cost=0.03 c_art=0 | Mechs: states=[mountain]; counters=[strata]; triggers=[art_fired,was_hit,was_hit]
    - *Rule:* Toggles a stance: you strike and cast slower and take less damage, and every hit you take adds an Earth stack for 12 s and a Stratum, and is answered by a free Physical hit of 0.6 (once every 3 s). Firing it again leaves the stance.
  - `weigh-the-heart` (Weigh the Heart (Quyền Tâm), from `tech:heavenly-pivot-true-canon`) — `phys/metal` tags=[metal,judgement,heavy] cd=6s cost=0.05 c_art=3 | Mechs: triggers=[always,always,always,always,always,always,always,always,always,always,hit_landed]
    - *Rule:* A judgement art: a Metal (Physical) hit that deals 3 % more for every element stack the foe carries (Fire, Water, Earth, Metal, Wood, Ice, Thunder, Wind and Light debuff stacks: every engine element pile, no cap), then strips 2 stacks from the foe's largest buff pile (the engine's reading of "its two longest buffs"). It cannot crit; the sect says a verdict should not be lucky.
  - `north-star-writ` (North Star Writ (Bắc Thần Hịch), from `tech:heavenly-pivot-true-canon`) — `phys/metal` tags=[metal,seal,writ] cd=8s cost=0.04 c_art=1.4 | Mechs: counters=[named]; triggers=[art_fired,always,pulse]
    - *Rule:* A writ under the Pole Star's seal (a seal art): a Metal strike that Names the foe for 8 s. While it is Named your companions and summons deal 30 % more to it, and each second it is above half its health it takes Withering for 2 s (a curse: it takes half healing).
  - `stone-warden-call` (Stone Warden Call (Thạch Vệ Triệu), from `tech:heavenly-pivot-true-canon`) — `elem/earth` tags=[earth,summon,cairn] cd=9s cost=0.08 c_art=0.8 | Mechs: steps(2); triggers=[art_fired,always,step_unlocked,step_unlocked]
    - *Rule:* Raises a stone warden for 14 s that strikes for 0.7 Physical every 3 s, 8 % faster per 3 Earth stacks you hold. Fired again with 6 Earth stacks it spends 6 for a second warden; then with 12 stacks and either 3 deep-vein arts in 10 s, under half health or a Slowed foe it spends 12 for two fast wardens and a 4 times slam.
  - `ambush-talisman` (Ambush Talisman (Phục Kích Phù), from `tech:nine-seal-ledger`) — `elem/-` tags=[seal,talisman,trap,held] cd=3s cost=0.04 c_art=0.5 | Mechs: steps(2); counters=[seal]; triggers=[art_fired,art_fired]
    - *Rule:* Lays a hidden talisman, up to 3: your next hit that lands springs them all, delaying the foe's slowest art 0.8 s and striking for a free Chaos hit each. Every seal you fire adds a Seal. With 3 Seals, an Exposed foe, or another seal fired the same pulse the talisman is a Snare that spends 2 Seals, strikes 3 times harder and exposes; the one after, with 4 Seals and either the foe at 50 % health or you at 40 % or less, is a Death Trap at 5 times that spends 4 Seals.
  - `frozen-hour-seal` (Frozen Hour Seal (Đình Thời Ấn), from `tech:nine-seal-ledger`) — `elem/-` tags=[seal,time,curse] cd=5s cost=0.05 c_art=1.2 | Mechs: empower(1); statuses=[slowed_time(3s)]; counters=[seal]; triggers=[hit_landed,art_fired]
    - *Rule:* A seal hit that lays 2 Slowed Time, and every Slowed Time stack on the foe brings each of your other arts 0.25 s closer to ready. If you hold 2 Seals and the foe holds Slowed Time, the Ambush Talisman was set in the last 3 s, or you hold 4 Seals, the seal becomes the Hour Stopped: 2.5 times the force, 3 more Slowed Time, 3 Seals spent and all your other arts 1 s closer.
  - `branding-seal` (Branding Seal (Lạc Ấn), from `tech:nine-seal-ledger`) — `elem/-` tags=[seal,soul,heavy] cd=5s cost=0.06 c_art=1 | Mechs: empower(1); counters=[seal]; convert=soul(40%); triggers=[art_fired]
    - *Rule:* A heavy seal strike of which 40 % is turned into Soul damage, passing wards and body. With 2 Seals and either 2 Slackened Soul on the foe, the foe at 50 % health or less, or another ledger seal fired the same pulse, the brand is Sunk to the Soul: 3 times the force, entirely Soul, and it spends 2 Seals.
  - `quarry-offering` (Quarry Offering (Thạch Tế), from `tech:deep-vein-scripture`) — `elem/earth` tags=[earth,heavy,offering] cd=5s cost=0.08 c_art=0.8 | Mechs: buff=2stk/10s; steps(2); hp_cost=0.07; triggers=[art_fired,always,step_unlocked,step_unlocked]
    - *Rule:* Costs 7 % of your health as well as linh lực, gives 8 Earth stacks for 15 s, and every 5 Earth stacks you hold make your Earth hits deal 3 % more (no cap). Fired again with 8 stacks it spends 8 for a 1.8 times hit and heals 5 %; then with 14 stacks and either 3 deep-vein arts in 8 s or under 40 % health it spends 14 for a 4.5 times Sundering hit and heals 10 %.
  - `millstone-palm` (Millstone Palm (Ma Thạch Chưởng), from `tech:deep-vein-scripture`) — `elem/earth` tags=[earth,palm,millstone,quick] cd=6s cost=0.07 c_art=0.6 | Mechs: debuff=2stk/6s; statuses=[bleed(s)]; convert=phys(50%); triggers=[hit_landed]
    - *Rule:* Half of this Earth hit lands as Physical, meeting body defences instead, and it lays 2 Earth stacks and a Bleed. Every 4 Earth stacks on the foe grind a further Bleed into it on each landing.
  - `aftershock-slam` (Aftershock Slam (Dư Chấn Kích), from `tech:deep-vein-scripture`) — `elem/earth` tags=[earth,slam,heavy,quake] cd=9s cost=0.08 c_art=0.7 | Mechs: counters=[quake]; triggers=[art_fired,art_fired]
    - *Rule:* Every heavy art you fire, this one included, counts a tremor. Each third tremor repeats the art that just fired at half strength.
  - `soul-song-seal-ledger-stamp` (Ledger Stamp (Lục Ấn Áp), from `item:soul-song-seal-ledger-seal`) — `elem/-` tags=[seal,artifact,heavy] cd=5s cost=0.05 c_art=2.4 | Mechs: empower(1); counters=[seal]; triggers=[art_fired]
    - *Rule:* Counts as a Nine Seal Ledger art. A slow, heavy seal stamp that adds a Seal. With 2 Seals and either an Exposed foe, a Slackened Soul foe, or another ledger seal fired the same pulse, the stamp is entered in the ledger: 2.8 times as hard, it spends 2 Seals and exposes the foe.
- **Equipped Wards:**
  - `long-road-ward` (Long-Road Ward (Trường Lộ Hộ Thể), from `general-long-road-robe`) (payload=all:394, model=drain, drain=0.377)

### 4. Gear & Artifact Sets
- **Named `soul-song-seal-ledger-seal`** — Ledger Seal (Lục Ấn) (G3, base `an`, el `-`, fam `soul-song-seal`) | Mods: attack_pct +18 [seal]; art_speed_pct +10 [seal]; x_soul +6; status_duration_pct +12; than_thuc_pct +2; linh_luc_pct +3
- **Named `general-long-road-robe`** — Long-Road Robe (Trường Lộ Bào) (G3, base `dao_bao`, el `-`, fam `general`) | Mods: than_thuc_pct +8; khi_huyet_pct +15; defense_pct +6; resist_pct +150; status_resist_pct +10
- **Named `soul-song-seal-echoing-ring`** — Echoing Ring (Hồi Âm Giới) (G3, base `nhan`, el `-`, fam `soul-song-seal`) | Mods: x_soul +12; art_speed_pct +12 [soul]; than_thuc_pct +4; linh_luc_regen_inc_pct +8; status_duration_pct +10
  - *Item Effect* **Echo**: When one of your arts lands a hit, it has a 25 % chance to strike again for free: c_trig 0.5, same tags, once per firing, inside the trigger budget.
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `tho` · **Targets (6):** 3 keystones, 3 notables
  - **KEYSTONE `8999` Layered Earth (Hậu Thổ Tích)**: block_rating +75; defense_pct +20 | Effect **Layered Earth (Hậu Thổ Tích)**: Each hit you block raises your defence by 3 % until the fight ends, cap +30. Closes: your evade counts nothing. | **CLOSES (Downside):** your evade counts nothing
  - **KEYSTONE `3839` Earth Vein Tap (Địa Mạch Dẫn)**: formation_power_pct +25; linh_luc_regen_inc_pct +31.2 | Effect **Earth Vein Tap (Địa Mạch Dẫn)**: While your own formation stands, linh lực regeneration +50 % increased; with none, none. Closes: no linh lực regeneration while no formation of yours stands. | **CLOSES (Downside):** no linh lực regeneration while no formation of yours stands
  - **KEYSTONE `3726` Open Sky (Không Thiên)**: defense_pct +30; ward_efficiency_pct +20 | Effect **Open Sky (Không Thiên)**: Your wards are 5 % stronger for each extra item slot you leave empty. Closes (tree keystone): artifact power -30 %. | **CLOSES (Downside):** artifact power -30 %
  - `notable 3461` **Mountain Hollow (Sơn Cốc)**: khi_huyet_pct +6.6; resist_pct +125 [physical]
  - `notable 4141` **Serpent Spear (Xà Mâu)**: attack_pct +6 [kim]; accuracy_pct +8
  - `notable 723` **Metal Marrow (Kim Tủy)**: can_cot +1.33; attack_pct +6 [kim]
- **The Way:** canonical=`can_bang` · facet=`Thiên Bình (Heavenly Scales) / Quân Hành (Equilibrium)` · unlocked=`can_bang` · scripted=`none`
  - **Way `can_bang` (Cân Bằng Đạo — Thiên Bình Quân Hành):** Way of Dynamic Equilibrium. Equalizing health and qi gaps, curbing runaway leads, and turning balance into unyielding law. (theme_stats: `attack_pct, dao_tam, defense_pct, healing_pct, khi_huyet_pct, linh_luc_pct, resist_pct, status_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `55818.5` (Global Rank `#33`, Realm Pct `32.5%`, vs Realm Median `0.969x`) · combat_proven=`True` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`13` · mechanic_arts=`12` · roles=`companion_summon, counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, convert, counters, debuff, effects, empower, heal, hp_cost, qi_restore, shield, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`seal` (3 layers) · enabler_layers=`4` · coherence=`100.0%` (`18` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Seal · 3-layer synergy · 12 mechanic arts (9 roles) · 100% coherent · 32% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_set_or_keystone_apex` (gear): Complete Artifact Set (full_sets >=1) OR Apex Keystone Web (keystones >=3 & tree.targets >=10) [full_sets=0/1 (active=0), ks=3/3 & targets=6/10]; `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=6/7, keystones=3, aux=2]; `lv9_combat_strong` (tactics): Strong combat payoff (realm_elo_pct >=65% OR elo_vs_median >=1.00 OR global_rank <=5) [realm_pct=32%, vs_med=0.969x, global=#33]

---

## #37 — Úy Thương Điền (蔚滄田) [`uy_thuong_dien`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 0) · Age 190y · Sex `F` · Tier `A` · CL `5` / BL `8`
- **Name Gloss:** Fields of deep blue-green water
- **Sect / Rank / Role:** Trúc Thực Viên (chinh/minor; Garden of the Bamboo Seed) | Rank: truong_lao | Role: Elder of the Water Fields (Thủy Điền), the flood terraces below the grove; keeper of the garden's rain record
- **Wants:** One fallow year for the grove, before the land and the rats decide it for them.
- **Secret:** Since 1150 she has kept a second grove at Tử Trúc Lâm, grown from old sixty-year seed she saved before 1050, against the day the head's grove fails. Planting it says she expects him to fail, so she has never told him.
- **Authored Build Thesis (`build_note`):** The flood elder: she drowns the ground and lets the garden's Wood do the rest.
- **Traits:** `personality`: Patient: cultivation_speed_pct +1; travel_speed_pct -8; Honest: tam_ma_resist_pct +1.6; stealth -1.6; Stubborn: status_resist_pct +6; escape_pct -2.4 | `calling`: Steward: mission_income_pct +1.7; travel_speed_pct -4 | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Brilliant (T2): Comprehension (ngộ tính) gift. (ngo_tinh +12; cultivation_speed_pct +3) | `path`: One-element devotee: Has cultivated a single element to the exclusion of all else. (attack_pct +6 [own_top_element]) | `lifestyle`: Chronicler: Keeps records of the world's affairs; knows every lineage. (than_thuc_pct +2)

### 2. Stats & Foundation
- **Archetype:** `linh_thuc_su` · **Root Elements:** thuy:66, moc:55 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:68, can_cot:58, than_hon:64, khi_van:50, dao_tam:62, mi_luc:52
- **Skills:** linh_thuc:7, tran_phap:2

### 3. Techniques & Unlocked Combat Arts
- **MAIN `verdant-cycle-scripture`** — Verdant Cycle Scripture (Thanh Hoàn Kinh) (Tier 1, Layer 6/9) | Passives/Bonuses: khi_huyet_pct +12; stack_effect_pct +8 [moc]; stack_duration_pct +10 [moc]; healing_pct +6; art_cost_pct -6; health_regen_inc_pct +8; art_speed_pct +4 [moc] | Unlocks: `seed-of-spring, rooted-form, second-spring, harvest-bloom`
- **AUX_1 `flooded-field-verse`** — Flooded Field Verse (Thủy Điền Quyết) (Tier 1, Layer 9/9) | Passives/Bonuses: linh_luc_pct +10; art_speed_pct +8 [thuy]; stack_duration_pct +12 [thuy, debuff]; status_duration_pct +10 [curse]; stack_effect_pct +10 [moc]; linh_luc_regen_inc_pct +5 | Unlocks: `open-the-sluice, paddy-mud`
- **Unlocked Combat Arts (6 total):**
  - `seed-of-spring` (Seed of Spring (Xuân Chủng), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,seed,quick] cd=5s cost=0.04 c_art=1.1 | Mechs: buff=4stk/8s; empower(2); counters=[seed]; triggers=[hit_landed,hit_landed]
    - *Rule:* Hits and gives you 4 Wood stacks for 8 s; each landing banks a Seed (up to 3), and your next art fired, whatever it is, sprouts every banked Seed into 4 more Wood stacks on you, 3 Poison on the foe and a 1.5 % heal. Fired with 4 Seeds (spent; every Wood art you land plants one) and 8 Wood stacks on you, the hit lands 3.5 times as hard; or with 8 Poison stacks on the foe (eaten, every 4 also a Chaos hit) it lands 2.5 times as hard.
  - `rooted-form` (Rooted Form (Cắm Rễ Thế), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,buff,stance,form] cd=6s cost=0.03 c_art=0 | Mechs: states=[rooted]; counters=[seed]; triggers=[art_fired,pulse,pulse]
    - *Rule:* Toggles Rooted Form: health regeneration, healing and damage reduction up, arts 20 % slower, and Thorn Rain is suppressed. Each pulse in the form puts 2 Poison stacks on the foe and plants a Seed, plus 2 more Poison for every 10 Wood stacks you hold.
  - `second-spring` (Second Spring (Tái Xuân), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,heal,spring] cd=8s cost=0.05 c_art=0 c_heal=2.5 | Mechs: steps(2); counters=[spring,seed]; guards(1); triggers=[heal_restored,heal_restored]
    - *Rule:* Heals you when you are at 95 % health or less. Every heal from a healing art counts a Spring, and at 3 Springs your last art fires again at 40 % (once more per further 3), resetting the count. Fired with 6 Wood stacks, 2 Seeds or in Rooted Form it heals more and strikes; the firing after that, with 3 Springs or you at 40 % health or less, heals hugely, strikes for a great hit and fires your last art again in full.
  - `harvest-bloom` (Harvest Bloom (Thu Hoạch Khai Hoa), from `tech:verdant-cycle-scripture`) — `elem/wood` tags=[wood,poison,bloom,heavy] cd=6s cost=0.05 c_art=1.6 | Mechs: debuff=2stk/8s; empower(3); counters=[seed]; triggers=[empowered]
    - *Rule:* A heavy Wood hit that lays 2 Poison stacks for 8 s. With 12 Poison stacks on the foe it harvests them, every 2 blooming as a Chaos hit and a heal; or it spends 4 Seeds, or 10 of your own Wood stacks (every 5 blooming as a Chaos hit). Any harvest hits four times as hard and ripples once more.
  - `open-the-sluice` (Open the Sluice (Khai Áp), from `tech:flooded-field-verse`) — `elem/water` tags=[water,cold,field] cd=7s cost=0.03 c_art=0 | Mechs: counters=[flood_sec]; guards(1); triggers=[art_fired,pulse,always]
    - *Rule:* Floods the terrace for 3 s (4 initial flood_sec -> 3 pulses after first pulse-start decay, leaving Rooted Form intact; +3 from Measured Flood -> 6 pulses). While the flood holds, the foe carries 3 stacks of Slowed Time (18 % slower, about a fifth) and your Chaos damage and Wood poison ticks ignore 80 points of the foe's resistance.
  - `paddy-mud` (Paddy Mud (Điền Nê), from `tech:flooded-field-verse`) — `elem/water` tags=[water,cold] cd=5s cost=0.04 c_art=1.6 | Mechs: debuff=1stk/8s; empower(1); counters=[flood_sec]
    - *Rule:* A heavy mud-tide blow laying 1 Water stack for 8 s. While your flood (flood_sec) or a Field is up, it hits 30 % harder, lays 2 more Water stacks for 8 s, holds the foe Bound and Off Guard for 1 s, and delays its next ready art by 0.5 s.

### 4. Gear & Artifact Sets
- **Named `ttv-rain-measure-gourd`** — Rain-Measure Gourd (Lượng Vũ Hồ Lô) (G3, base `ho_lo`, el `thuy`, fam `water`) [unique, holder=uy_thuong_dien(MATCH)] | Mods: attack_pct +16 [thuy]; stack_duration_pct +30 [thuy, debuff]; linh_luc_pct +10; khi_huyet_pct +10
  - *Item Effect* **Measured Flood**: Rain-Measure Gourd: Water field floods you lay (Open the Sluice or any Water field art) last 3 s longer (+3 flood_sec), and when the flood ends the foe keeps its slow (3 stacks of Slowed Time) for 1 more second.
- **Named `ttv-flood-terrace-fan`** — Fan of the Flood Terraces (Thủy Điền Phiến) (G3, base `phien`, el `thuy`, fam `water`) [unique, holder=uy_thuong_dien(MATCH)] | Mods: attack_pct +14 [thuy]; art_speed_pct +10 [thuy]; stack_effect_pct +18 [moc, buff]; linh_luc_pct +8
- **Named `ttv-fisher-oilskin`** — Fisher's Oilskin (Ngư Du Bào) (G3, base `dao_bao`, el `thuy`, fam `water`) [unique, holder=uy_thuong_dien(MATCH)] | Mods: khi_huyet_pct +10; health_regen_inc_pct +20; resist_pct +120 [cold]; linh_luc_regen_inc_pct +8
- **Artifact Sets (Active & Partial):**
  - **The Rain Record (Vũ Ký Tam Bảo)** (`ttv-rain-record`, 3/3 — COMPLETE) | Equipped: `ttv-rain-measure-gourd, ttv-flood-terrace-fan, ttv-fisher-oilskin`
    - *Unlocked (2pc):* attack_pct +8 [thuy]; health_regen_inc_pct +12
    - *Unlocked (3pc):* none | Effect **The Flood Feeds the Garden (Thủy Dưỡng Điền)**: The Rain Record, full set (3 pieces): each second your flood (flood_sec) or a Field stance is up, you gain 1 Wood buff stack for 6 s. When the flood ends, each Wood buff stack on you heals you for 1 % of your maximum health.
    - *Set Story:* The gauge, the terrace fan and the coast oilskin, all of the Water Fields. She holds all three and carries them to Tử Trúc Lâm and back, which the head has not noticed.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `thuy` · **Targets (6):** 1 keystones, 5 notables
  - **KEYSTONE `9013` Water Begets Wood (Thủy Sinh Mộc)**: health_regen_pct +2.52; linh_luc_pct +25 | Effect **Water Begets Wood (Thủy Sinh Mộc)**: Your Water buff stacks also count as Wood buff stacks. Closes: Earth arts you slot deal 50 % less. | **CLOSES (Downside):** arts of Earth (Thổ) you slot deal 50 % less
  - `notable 5003` **Rising Tide (Trướng Triều)**: stack_effect_pct +16 [thuy, buff]; linh_luc_regen_pct +0.17
  - `notable 5012` **Moon over the Tide (Nguyệt Triều)**: stack_effect_pct +16 [thuy, buff]; attack_pct +6 [thuy] | Effect **Tide (Thủy Triều)**: Your Water damage rises and falls in a 6-pulse cycle: L5 +0 to +20.
  - `notable 5055` **Tangled Current (Loạn Lưu)**: curse_effect_pct +10; status_duration_pct +13.3 [curse]
  - `notable 6679` **Reed Spear (Vi Thương)**: attack_pct +6 [moc]; attack_pct +6 [thuy]
  - `notable 6673` **Bending Reed (Khúc Vi)**: evade_pct +2.6; health_regen_inc_pct +13.3
- **The Way:** canonical=`thuy` · facet=`Vũ (Rain) / Triều (Tides)` · unlocked=`thuy` · scripted=`none`
  - **Way `thuy` (Thủy Đạo — Nhược Thủy):** Water — Like Water. Deep linh lực pools, art-chain flows, 12-second tidal waves, monsoon healing, and river travel. (theme_stats: `art_cost_pct, art_speed_pct, attack_pct, escape_pct, healing_pct, health_regen_inc_pct, health_regen_pct, linh_luc_pct, linh_luc_regen_inc_pct, linh_luc_regen_pct, stack_effect_pct, travel_speed_pct, ward_efficiency_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `38043.7` (Global Rank `#110`, Realm Pct `66.7%`, vs Realm Median `1.075x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`6` · mechanic_arts=`6` · roles=`counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, counters, debuff, effects, empower, guards, heal, states, statuses, steps`
- **Synergy & Coherence:** focal=`water` (5 layers) · enabler_layers=`5` · coherence=`89.5%` (`17` matched / `2` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Water · 5-layer synergy · 6 mechanic arts (7 roles) · 90% coherent · 67% realm Elo
- **Dead Scoped Mods:** `tree:5003:stack_effect_pct['thuy', 'buff']; tree:5012:stack_effect_pct['thuy', 'buff']`
- **Next Build Level Gaps (blocking BL9):** `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=6/7, keystones=1, aux=1]; `lv9_detailed_thesis` (foundation): Detailed build thesis (note >=80 chars) [note=78/80 chars]; `lv9_interactive_loop` (techniques): Deep interactive loop ((arts >=7 OR (arts >=6 & ward/reserve >=1)), combat_roles >=5, distinct_mechanics >=6) [arts=6 (wards+res=0), roles=7/5, dmech=10/6]

---

## #38 — Ôn Trọng Lương (溫重梁) [`on_trong_luong`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 1) · Age 190y · Sex `M` · Tier `A` · CL `7` / BL `8`
- **Name Gloss:** The heavy beam
- **Sect / Rank / Role:** Unaffiliated / Rogue | Rank: - | Role: Head of the Ôn of Song Kiều: the twin bridges and their tolls
- **Wants:** The ore toll raised by a tenth, and a third bridge with an Ôn toll on it before the Pivot thinks to build one of its own, and a fifth of Chân Kim's good-side fee, since every miner in his granddaughter's line crosses his north bridge.
- **Secret:** The north bridge's eastern pillar has been cracked since the flood that killed his father. He has had it faced over twice, and the raised toll would pay to rebuild it before a loaded ore cart finds the crack.
- **Authored Build Thesis (`build_note`):** Learned the clan's Twin Span Pillar Method first (clans.techniques.json); bought the Mountain Heart Canon in 1080 and formed his core on it.
- **Traits:** `personality`: Ambitious: cultivation_speed_pct +1; tam_ma_resist_pct -1.6; Greedy: mission_income_pct +3.4; tam_ma_resist_pct -1.6; Calm: qi_deviation_pct -2.4; status_resist_pct -6 | `calling`: Merchant: travel_speed_pct +4; tam_ma_resist_pct -0.8 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Clan heir: Born into a cultivating clan; resources early, duties always. (khi_van +3) | `talent`: Robust (T2): Bone and body (căn cốt) gift. (can_cot +12; khi_huyet_pct +4) | `path`: Body-tempered: Has tempered flesh and bone as hard as the art; takes blows others die of. (khi_huyet_pct +6; defense_pct +4) | `lifestyle`: Go player: Plays weiqi; sees ten moves ahead in politics too. (formation_power_pct +3)

### 2. Stats & Foundation
- **Archetype:** `the_tu` · **Root Elements:** tho:56, moc:50, thuy:26 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:56, can_cot:72, than_hon:50, khi_van:58, dao_tam:60, mi_luc:46
- **Skills:** tran_phap:3

### 3. Techniques & Unlocked Combat Arts
- **MAIN `mountain-heart-canon`** — Mountain Heart Canon (Sơn Tâm Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: khi_huyet_pct +12; body_shield_pct +8; stack_effect_pct +10 [tho]; stack_duration_pct +15 [tho]; damage_more +2 [tho]; block_rating +6 | Unlocks: `mountain-stance, sinking-weight, bastion-reprisal, strata-hammer`
  - *Tech Effect* **Debt Stone**: Mountain Heart Canon (passive art, layer 1, authored wish d11): every 20 % of maximum health lost in a fight counts (approximated as 6 damaging hits); your next hit deals +25 % of that threshold (approximated as a free c 0.75 Physical hit). Also arms Fished from the Shallows when Debt Stone is ready.
- **AUX_1 `mountain-bone-body-art`** — Mountain Bone Body Art (Sơn Cốt Thể Thuật) (Tier 0, Layer 6/6) | Passives/Bonuses: block_rating +8; body_shield_pct +4; resist_pct +40 [physical]; attack_pct +1.5 [force] | Unlocks: `mountain-root-stance, bone-turning-palm`
- **Unlocked Combat Arts (6 total):**
  - `mountain-stance` (Mountain Stance (Trấn Sơn Thế), from `tech:mountain-heart-canon`) — `elem/earth` tags=[earth,stance,mountain] cd=4s cost=0.03 c_art=0 | Mechs: states=[mountain]; counters=[strata]; triggers=[art_fired,was_hit,was_hit]
    - *Rule:* Toggles a stance: you strike and cast slower and take less damage, and every hit you take adds an Earth stack for 12 s and a Stratum, and is answered by a free Physical hit of 0.6 (once every 3 s). Firing it again leaves the stance.
  - `sinking-weight` (Sinking Weight (Trầm Trọng Ấn), from `tech:mountain-heart-canon`) — `elem/earth` tags=[earth,seal,weight] cd=6s cost=0.06 c_art=2.6 | Mechs: debuff=3stk/6s; steps(2); triggers=[step_unlocked]
    - *Rule:* An Earth seal that lays 3 Earth stacks on the foe. Fired again it spends 6 of them for a heavier hit and 2 Slowed Time (or opens on 4 Strata), then spends 9 for a 3.5 times hit, 3 more Slowed Time and a 2 s delay on every foe art (or opens in Mountain Stance, or on a foe already Slowed 4 deep).
  - `bastion-reprisal` (Bastion Reprisal (Bích Lũy Báo), from `tech:mountain-heart-canon`) — `elem/earth` tags=[earth,ward,bulwark] cd=9s cost=0.06 c_art=2.2 | Mechs: empower(2); counters=[strata]; triggers=[art_fired,shield_broken]
    - *Rule:* Raises a body shield of 12 % of your health; whenever a body shield of yours breaks it bursts into a free Physical hit of 2.5, 6 Earth stacks on the foe and 2 Strata. If the wall still stands (10 % of health) or you hold Mountain Stance the slam hits 3 times as hard, and spending 8 of your Earth stacks makes it a further 2.5 times.
  - `strata-hammer` (Strata Hammer (Tầng Nham Chùy), from `tech:mountain-heart-canon`) — `phys/earth` tags=[earth,hammer,heavy,strata] cd=7s cost=0.08 c_art=3.8 | Mechs: steps(2); counters=[strata]; triggers=[art_fired]
    - *Rule:* Every Earth art you fire, this one included, lays a Stratum on you (no cap). The hammer falls plain, then as a Fault Line at 2.5 times (spending 4 Strata and up to 6 of the foe's Earth stacks), then as a Collapse at 5 times that Sunders the foe (needs 8 Strata, spends them, and also needs the foe Slowed 3 deep, three canon arts within 2 s, or Mountain Stance); a failed step starts the chain over.
  - `mountain-root-stance` (Mountain Root Stance (Sơn Căn Thế), from `tech:mountain-bone-body-art`) — `phys/-` tags=[body,stance,buff] cd=6s cost=0.03 c_art=1 | Mechs: states=[mountain-root]; triggers=[art_fired,was_hit,always]
    - *Rule:* Toggles Mountain Root: 20 % less damage taken, +15 block and a little health regeneration, but your arts are 20 % slower and Rolling Barrage Fist is suppressed. In the form every hit you take strikes back (twice a pulse at most), and each 5 % of health held as body shield adds 4 resistance.
  - `bone-turning-palm` (Bone-Turning Palm (Chuyển Cốt Chưởng), from `tech:mountain-bone-body-art`) — `phys/-` tags=[palm,heavy,body] cd=4s cost=0.05 c_art=2.3 | Mechs: statuses=[qi_disruption(s)]; convert=force(50%)
    - *Rule:* A heavy palm whose force passes through the body: half of the blow lands as Force and meets the foe's Force defence instead of its Physical one, and it leaves a Qi Disruption. It counts as a palm art for any echo.

### 4. Gear & Artifact Sets
- **Named `cl-keystone-toll-seal`** — Keystone Toll Seal (Thu Kiều Ấn) (G3, base `an`, el `tho`, fam `earth`) [unique, holder=on_trong_luong(MATCH)] | Mods: defense_pct +12; khi_huyet_pct +12; block_rating +30; resist_pct +8
  - *Item Effect* **The Toll**: Keystone Toll Seal (cl-keystone-toll-seal): each attack you block drains 1% of the attacker's linh lực into your own.
- **Named `cl-east-pillar-shield`** — East Pillar Shield (Đông Trụ Thuẫn) (G3, base `thuan`, el `tho`, fam `earth`) [unique, holder=on_trong_luong(MATCH)] | Mods: defense_pct +10; block_rating +15; khi_huyet_pct +12; resist_pct +120 [physical]
- **Named `cl-flood-year-coat`** — Flood-Year Coat (Hồng Niên Giáp) (G3, base `giap`, el `tho`, fam `earth`) [unique, holder=on_trong_luong(MATCH)] | Mods: khi_huyet_pct +12; body_shield_pct +19; health_regen_inc_pct +20; defense_pct +10
- **Artifact Sets (Active & Partial):**
  - **Twin Bridges (Song Kiều Tam Kiện)** (`cl-twin-bridges`, 3/3 — COMPLETE) | Equipped: `cl-keystone-toll-seal, cl-east-pillar-shield, cl-flood-year-coat`
    - *Unlocked (2pc):* defense_pct +5; block_rating +8
    - *Unlocked (3pc):* none | Effect **Pillar in the Flood (Lưu Trung Trụ)**: Twin Bridges, full set (3 pieces): while above half health you gain delay and push immunity; every fifth attack you block burns 3% of the attacker's max linh lực into your own.
    - *Set Story:* The toll seal his father cut in 900, the pillar face and the flood coat: the Ôn bridges as one man wears them.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `tho` · **Targets (6):** 1 keystones, 5 notables
  - **KEYSTONE `3838` Immovable Mountain (Bất Động Sơn)**: attack_pct +22.5 [slow]; khi_huyet_pct +25; block_rating +25; resist_pct +312 [physical] | Effect **Immovable Mountain (Bất Động Sơn)**: Slowed Time and timer delays never land on you. Closes: art speed modifiers do nothing for you. | **CLOSES (Downside):** art speed modifiers do nothing
  - `notable 715` **Earth Root (Thổ Căn)**: attack_pct +6 [tho]; block_rating +10
  - `notable 3724` **Earthen Gate (Thổ Môn)**: block_rating +10; khi_huyet_pct +6.6
  - `notable 3051` **Five Peaks (Ngũ Nhạc)**: khi_huyet_pct +6.6; block_rating +10
  - `notable 3250` **Stone Bailey (Thạch Lũy)**: body_shield_pct +7.8; khi_huyet_pct +6.6
  - `notable 3258` **Bulwark (Kiên Lũy)**: body_shield_pct +9.8; resist_pct +93 [force]
- **The Way:** canonical=`tho` · facet=`Sơn Thể (Mountain Body)` · unlocked=`-` · scripted=`way=`tho`, facet=`Sơn Thể (Mountain Body)`, trigger=`on_kd_late_or_na``
  - **Way `tho` (Thổ Đạo — Bất Động Sơn):** Earth — Unmoving Mountain. Gravity health-scaled Force, mountain block, timer-delaying quakes, Dust Wall stacks, and Deep Roots. (theme_stats: `attack_pct, block_rating, body_shield_pct, defense_pct, health_regen_pct, khi_huyet_pct, resist_pct, resist_pen_pct, stack_duration_pct, stack_effect_pct, timer_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `52337.0` (Global Rank `#41`, Realm Pct `99.0%`, vs Realm Median `1.479x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`6` · mechanic_arts=`6` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike` · distinct_mechanics=`buff, convert, counters, debuff, effects, empower, shield, states, statuses, steps`
- **Synergy & Coherence:** focal=`earth` (5 layers) · enabler_layers=`4` · coherence=`83.3%` (`5` matched / `1` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Earth · 5-layer synergy · 6 mechanic arts (7 roles) · 83% coherent · 99% realm Elo
- **Dead Scoped Mods:** `tree:3838:attack_pct['slow']`
- **Next Build Level Gaps (blocking BL9):** `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=6/7, keystones=1, aux=1]; `lv9_unlocked_way` (dao): Unlocked Way (ways_unlocked >=1) [ways_unlocked=0/1 (none)]; `lv9_interactive_loop` (techniques): Deep interactive loop ((arts >=7 OR (arts >=6 & ward/reserve >=1)), combat_roles >=5, distinct_mechanics >=6) [arts=6 (wards+res=0), roles=7/5, dmech=10/6]; `lv9_tight_synergy` (gear): Tight tag synergy (synergy_coherence >=0.85 AND scoped_mods_dead <=2) [coherence=83%, dead=1/2]

---

## #39 — Thẩm Chiếu Ảnh (沈照影) [`tham_chieu_anh`] · Group: `flagship_heroine`

### 1. Character & Lore Context
- **Identity:** Realm `truc_co` (Trúc Cơ stage 0) · Age 16y · Sex `F` · Tier `A` · HEROINE · CL `9` / BL `6`
- **Name Gloss:** Shadowed Reflection — daylight caught cleanly on the dark rim of a solar eclipse
- **Sect / Rank / Role:** Thiên Xu Tông (trung/great; Sect of the Heavenly Pivot) | Rank: noi_mon | Role: Sixteen-year-old Foundation prodigy of Bắc Thần Điện; noticed by Grand Arbiter Từ Nhật Minh during the solar halo of 1196 for her dual light-and-shadow mirror sense
- **Wants:** To master the Sun-and-Shade array without becoming as sealed off from living warmth as her secluded patron Từ Nhật Minh — and to meet someone whose gaze neither flinches from her shadow nor flatters her brilliance.
- **Secret:** Her eclipse resonance was not pure Light at all: during the 1196 halo she instinctively drank a stray thread of northern Umbral qi to shield a burning orchard below the ridge, and still hides a blackened bronze shard in her sleeve that warms whenever Khương Trực Kiếm argues with her about sect law.
- **Authored Build Thesis (`build_note`):** Eclipse mirror prodigy under Bắc Thần Điện: balances corona glare with silent shadow angles inside Seven-Star formations.
- **Traits:** `personality`: Calm: qi_deviation_pct -2.4; status_resist_pct -6; Cautious: evade_pct +1.6; khi_huyet_pct -4; Honest: tam_ma_resist_pct +1.6; stealth -1.6 | `calling`: Formation master: formation_power_pct +1.2; escape_pct -1.2 | `upbringing`: Scholar's child: Grew up among books and examinations; reads old script. (than_thuc_pct +4) | `talent`: Brilliant (T2): Comprehension (ngộ tính) gift. (ngo_tinh +12; cultivation_speed_pct +3); Deep (T2): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +12; soul_res_pct +6) | `path`: Flawless foundation: Built every stage without a crack; slow and sure. (breakthrough_chance +3; linh_luc_pct +4) | `lifestyle`: Go player: Plays weiqi; sees ten moves ahead in politics too. (formation_power_pct +3) | `coping`: Cold detachment: Copes by feeling nothing at all; people notice. (tam_ma_resist_pct +4; mi_luc -5)

### 2. Stats & Foundation
- **Archetype:** `tran_su` · **Root Elements:** kim:72, tho:56 · **Variant Roots:** quang:78, am:44
- **Thiên Phú (6 stats):** ngo_tinh:86, can_cot:62, than_hon:82, khi_van:76, dao_tam:74, mi_luc:78
- **Skills:** tran_phap:4

### 3. Techniques & Unlocked Combat Arts
- **MAIN `tinh_quang_xu_kinh`** — Starlight Pivot Canon (Tinh Quang Xu Kinh) (Tier 1, Layer 4/9) | Passives/Bonuses: linh_luc_pct +10; attack_pct +7 [light]; crit_chance_pct +4 [light]; crit_damage_pct +15 [light]; pierce_pct +3; linh_luc_regen_inc_pct +6 | Unlocks: `star-plucked-lance, starlight-pivot-aegis`
- **AUX_1 `u_xu_anh_kinh`** — Umbral Pivot Shadow Canon (U Xu Ảnh Kinh) (Tier 1, Layer 3/9) | Passives/Bonuses: than_thuc_pct +10; attack_pct +6 [am]; evade_pct +3; stack_effect_pct +10 [am, debuff]; stack_duration_pct +12 [am, buff]; linh_luc_regen_inc_pct +5 | Unlocks: `umbral-pivot-veil`
- **Unlocked Combat Arts (3 total):**
  - `star-plucked-lance` (Star-Plucked Lance (Trích Tinh Quang Thương), from `tech:tinh_quang_xu_kinh`) — `elem/-` tags=[light,quang,pierce] cd=4s cost=0.045 c_art=2.1 | Mechs: empower(1); convert=light(100%); bypass=0.2; triggers=[hit_landed]
    - *Rule:* Condenses Trích Tinh Phong's high-ridge starlight into a piercing Light lance bypassing 20% of enemy wards. Against a Blinded foe it empowers to 1.45x force with 35% ward bypass; crits restore 2.5% max linh lực and inflict 1 Blinded stack (3 s).
  - `starlight-pivot-aegis` (Starlight Pivot Aegis (Tinh Quang Xu Thuẫn), from `tech:tinh_quang_xu_kinh`) — `elem/-` tags=[light,quang,ward] cd=6s cost=0.04 c_art=0 c_heal=0.5 | Mechs: counters=[star_aegis]; convert=light(100%); triggers=[art_fired,always,was_hit]
    - *Rule:* Raises a 5 s starlight-pivot ward that heals, cleanses 1 debuff stack, and grants +16% ward efficiency, +8% incoming damage dampening, and +6% crit chance. Taking a hit reflects a Light flare (c 0.45) that applies 1 Blinded stack (2.5 s), once per 2 s.
  - `umbral-pivot-veil` (Umbral Pivot Veil (U Xu Tế Ảnh), from `tech:u_xu_anh_kinh`) — `elem/dark` tags=[dark,am,chaos] cd=3.5s cost=0.035 c_art=1.35 | Mechs: debuff=1stk/7s; buff=2stk/7s; triggers=[art_fired,hit_landed]
    - *Rule:* Spins a dark pivot-ring that grants Veiled (2 s) and 2 Shadow Veil stacks (7 s), while inflicting 1 Shadow Erosion stack (7 s) and 1 Blinded stack (3 s) on hit.

### 4. Gear & Artifact Sets
- **Base `kinh`** (Kính, G2, el `quang`, roles=utility)
- **Base `ngoc_boi`** (Ngọc Bội, G1, el `kim`, roles=necklace)
- **Base `dao_bao`** (Đạo Bào, G1, el `tho`, roles=body_gear) | common_ward=Qi-Scattering Robe (Tán Khí Bào) (force:220)
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `quang` · **Targets (4):** 1 keystones, 3 notables
  - **KEYSTONE `8994` Heaven's Eye (Thiên Nhãn)**: crit_chance_pct +25; attack_pct +37.5 [light] | Effect **Heaven's Eye (Thiên Nhãn)**: Your crits against an Exposed foe deal L5 +20 on that hit. Closes: your ward strength is 30 % lower. | **CLOSES (Downside):** ward strength -30 %
  - `notable 819` **Clear Sight (Minh Thị)**: accuracy_pct +8; attack_pct +6 [light]
  - `notable 824` **Light Veil (Quang Mạc)**: defense_pct +4; resist_pct +150 [light]
  - `notable 827` **Radiance (Quang Huy)**: attack_pct +6 [light]; crit_chance_pct +4
- **The Way:** canonical=`nhat_thuc` · facet=`Nhật Viền Ảnh (Corona Rim Shadow)` · unlocked=`-` · scripted=`none`
  - **Way `nhat_thuc` (Nhật Thực Đạo — Nhật Thực Thiên Quang):** Way of the Eclipse. Fuses Darkness (Ám) eclipse veils and Light (Quang) corona supernovas — blinding and eroding foes through Shadow Veil evasion before detonating amplified Solar crits. (theme_stats: `accuracy_pct, art_speed_pct, attack_pct, crit_chance_pct, crit_damage_pct, evade_pct, pierce_pct, resist_pen_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `8730.4` (Global Rank `#740`, Realm Pct `25.5%`, vs Realm Median `0.684x`) · combat_proven=`False` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`3` · mechanic_arts=`3` · roles=`counter_state, debuff_status, defense_guard, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, bypass, cleanse, convert, counters, debuff, effects, empower, heal, qi_restore, statuses`
- **Synergy & Coherence:** focal=`light` (3 layers) · enabler_layers=`2` · coherence=`100.0%` (`9` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`partial`
- **Synergy Summary:** Light · 3-layer synergy · 3 mechanic arts (7 roles) · 100% coherent · 25% realm Elo
- **Next Build Level Gaps (blocking BL7):** `lv7_mechanic_kit` (techniques): Mechanic-rich active kit (mechanic_arts >=4, combat_roles >=4, distinct_mechanics >=4) [mech=3/4, roles=7/4, dmech=11/4]; `lv7_synergy_pillars` (gear): >=2 of 5 synergy engine pillars (set/custom artifacts, keystone route, active/scripted Way, 3-tech kit, thesis+route) [0/2 pillars (none)]

---

## #40 — Tô Cẩm Loan (蘇錦鸞) [`to_cam_loan`] · Group: `flagship_heroine`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 1) · Age 118y · Sex `F` · Tier `A` · HEROINE · CL `9` / BL `7`
- **Name Gloss:** Brocade Luan-Bird — phoenix-kin of crimson silk and measured song
- **Sect / Rank / Role:** Phượng Minh Cung (chinh/great; Palace of the Phoenix's Call) | Rank: chan_truyen | Role: Senior True Disciple and Envoy-Mistress of the Vermilion Pavilion; bridges the volcanic court of Phượng Minh Cung and the old Wutong Court
- **Wants:** To keep the old Wutong Court's Shao music alive beside the volcanic palace's ambition — and to meet a peer who can match three turns of her Phoenix Fan without flattering her or asking her to dim her flame.
- **Secret:** She secretly siphons surplus phoenix-silk commissions to repair the Wutong Court's cracked ritual bells behind Hall of Trust Elder Vưu Cẩm Thư's public ledger — and dances an unapproved, wilder Seventh Movement of the Shao alone on the ash-terrace at midnight because the palace's polite choreography feels too tight around her fire.
- **Authored Build Thesis (`build_note`):** Dances the Phoenix Fan on the Shao beat: sweeps overlapping ribbons of flame and wood-spark, testing every challenger until one can keep her cadence.
- **Traits:** `personality`: Brave: khi_huyet_pct +4; evade_pct -1.6; Honest: tam_ma_resist_pct +1.6; stealth -1.6; Gregarious: travel_speed_pct +8; stealth -1.6 | `calling`: Diplomat: mi_luc +1.2; khi_huyet_pct -2 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Merchant's child: Raised behind a counter; counts in their sleep. (mission_income_pct +8) | `talent`: Beautiful (T2): Charm (mị lực) gift. (mi_luc +12); Quick-minded (T1): Comprehension (ngộ tính) gift. (ngo_tinh +6) | `path`: Fire-tempered: Fire runs hot in them: quick temper, quick pulse, quick hand. (attack_pct +5 [fire]; art_speed_pct +3) | `lifestyle`: Qin player: Plays the guqin; their music steadies or unsettles qi. (tam_ma_resist_pct +2; mi_luc +2)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** hoa:74, moc:58 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:76, can_cot:64, than_hon:72, khi_van:68, dao_tam:74, mi_luc:86
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `five-virtue-phoenix-canon`** — Five-Virtue Phoenix Canon (Ngũ Đức Phượng Hoàng Kinh) (Tier 2, Layer 8/12) | Passives/Bonuses: linh_luc_pct +14; tam_ma_resist_pct +10; attack_pct +8 [hoa]; damage_more +3 [hoa]; stack_effect_pct +12 [hoa, debuff]; healing_pct +8; linh_luc_regen_inc_pct +6 | Unlocks: `furnace-heart, five-colour-plumage, phoenix-sings-high-ridge, perch-on-the-wutong`
  - *Tech Effect* **Birds Pay Court to the Phoenix**: Five-Virtue Phoenix Canon (passive art, layer 5, authored d36): Each hit your bird companions land lays on you the next Five-Colour Plumage colour you lack, at most once a pulse. Each time you spend a full plumage (five colours), you heal 3 % of your maximum health and your companions' next hits deal 30 % more.
- **AUX_1 `morning-sun-feather-fan`** — Morning Sun Feather Fan (Triêu Dương Vũ Phiến Quyết) (Tier 1, Layer 9/9) | Passives/Bonuses: attack_pct +8; attack_pct +6 [hoa]; art_speed_pct +10 [hoa]; crit_chance_pct +4 [hoa]; stack_duration_pct +10 [hoa, debuff]; evade_pct +2 | Unlocks: `flint-volley, hundred-plumes, wing-screen`
- **AUX_2 `shao-remnant-score`** — Shao Remnant Score (Thiều Âm Tàn Phổ) (Tier 1, Layer 6/9) | Passives/Bonuses: than_thuc_pct +8; x_soul +5 [soul]; art_speed_pct +6; status_duration_pct +10 [curse]; linh_luc_regen_inc_pct +5 | Unlocks: `thorn-lullaby, dawn-clouds-take-the-colour, remnant-next-movement`
  - *Tech Effect* **Playing Past the Break**: Shao Remnant Score (technique Effect, authored e4): Once a fight, firing Remnant Score's Next Movement right after its seventh attempts the eighth movement via a counted-chance meter (p = (thần hồn + khí vận) / 400). Success: 5 Slowed Time (5 s) on foe and +10 % linh lực. Failure: −10 % health and −10 % linh lực backlash. Restarts score at first either way.
- **Unlocked Combat Arts (11 total):**
  - `furnace-heart` (Furnace Heart (Lô Tâm Tích Nhiệt), from `tech:five-virtue-phoenix-canon`) — `elem/fire` tags=[fire,seal,heat] cd=4s cost=0.04 c_art=1.5 | Mechs: steps(1); counters=[heat]; triggers=[hit_landed,art_fired,always]
    - *Rule:* Every Fire hit you land builds 1 Heat and this art builds 3 (no cap; Heat fades slowly), and each Heat adds 1 % more Fire damage. When you have 4 Heat and either the foe has 15 Burn stacks or you fired two arts of the Red Sun Scripture within 3 s, this art vents: it hits two and a half times as hard, burns off up to 60 Burn stacks as Fire free hits (each stack burnt is one more free hit, no cap) and spends 4 Heat.
  - `five-colour-plumage` (Five-Colour Plumage (Ngũ Thải Vũ), from `tech:five-virtue-phoenix-canon`) — `elem/fire` tags=[fire,plumage] cd=4s cost=0.04 c_art=1.4 | Mechs: buff=2stk/6s; counters=[plumage,pl_c1,pl_c2,pl_c3,pl_c4,pl_c5,pl_added,pl_repeat,pl_repeat_wait,pl_armed,pl_active,pl_spent_flag,pl_bird_flag,pl_small_flag,pl_virtue_flag]; triggers=[art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,always,always,hit_landed,hit_landed]
    - *Rule:* A Fire hit laying 2 Fire buffs. Each art lays the plumage colour of its kind: Fire canon art, fan art, song art, heal or Wood art, ward. Two Fire arts that add no new colour lay 1 repeat colour. At five colours the plumage is spent: your next art deals L5 +20 more and heals 30 % of its damage (L5 +10 and 15 % if any colour was a repeat).
  - `phoenix-sings-high-ridge` (The Phoenix Sings on the High Ridge (Minh Ư Cao Cương), from `tech:five-virtue-phoenix-canon`) — `elem/fire` tags=[fire,song] cd=6s cost=0.05 c_art=1.8 | Mechs: debuff=2stk/6s; counters=[plumage]; triggers=[always,art_fired]
    - *Rule:* A sung burst of Fire around the holder laying 2 Burn stacks; deals 8 % more damage, lays 1 extra Burn stack, and restores 1 % linh lực for each Plumage colour currently held.
  - `perch-on-the-wutong` (Perch on the Wutong (Thê Ngô Đồng), from `tech:five-virtue-phoenix-canon`) — `elem/wood` tags=[wood,ward] cd=6s cost=0.04 c_art=0 | Mechs: buff=2stk/6s; states=[wutong-perch]; counters=[perch_bark]; triggers=[art_fired,pulse,art_fired]
    - *Rule:* Sets a still wutong field and raises a bark ward (4 % of max health). Each Composed second inside it grows the bark ward by another 4 %; the first Fire art after bark is gathered consumes the ward and releases it as Fire damage while the wutong field remains standing.
  - `flint-volley` (Flint Volley (Đả Thạch Liên Hỏa), from `tech:morning-sun-feather-fan`) — `elem/fire` tags=[fire,palm,quick] cd=9s cost=0.03 c_art=1 | Mechs: debuff=2stk/6s; steps(1); charges=3; triggers=[art_fired]
    - *Rule:* Holds 3 charges: each firing is a Fire hit that lays 2 Burn stacks for 6 s, and a spent charge refires after the minimum cooldown. Every quick Fire art you fire quickens all your arts by 4 % for 3 s, stacking. With 6 Fire buff stacks or 15 Burn on the foe, and another Red Sun art fired in the last 3 s, the firing becomes a Flashfire: four hits at nine tenths strength, spending up to 6 of your Fire buff stacks.
  - `hundred-plumes` (Hundred Plumes (Bách Vũ), from `tech:morning-sun-feather-fan`) — `elem/fire` tags=[fire,fan,feather,split] cd=4.5s cost=0.04 c_art=1.5 | Mechs: empower(1); split=[0.25, 0.25, 0.25, 0.25]; triggers=[hit_landed]
    - *Rule:* A sweep throwing 4 burning feathers; each feather that lands lays 1 Burn stack for 6 s. Against a foe carrying 5 or more Burn stacks, it throws 6 feathers instead.
  - `wing-screen` (Wing Screen (Dực Bình), from `tech:morning-sun-feather-fan`) — `elem/fire` tags=[fire,fan,ward] cd=5s cost=0.03 c_art=0 | Mechs: counters=[wing_guard]; triggers=[art_fired,always,was_hit]
    - *Rule:* The fan opened as a screen: raises a small ward and cuts the next hit taken by 25 %, laying 1 Burn stack for 6 s on the attacker.
  - `thorn-lullaby` (Thorn Lullaby (Cức Mộng Ru), from `tech:shao-remnant-score`) — `elem/-` tags=[song,heal,soul] cd=6s cost=0.05 c_art=1.8 c_heal=0.6 | Mechs: triggers=[art_fired,heal_restored]
    - *Rule:* Heals you and raises a body shield of 8 % of your health. Every time you are healed, from any source, thorns of the song strike the foe's soul (up to 3 times a pulse).
  - `dawn-clouds-take-the-colour` (Dawn Clouds Take the Colour (Triêu Hà Nhiễm Sắc), from `tech:shao-remnant-score`) — `elem/wood` tags=[song,soul,wood] cd=6s cost=0.04 c_art=0 | Mechs: counters=[dawn_clouds]; guards(1); triggers=[art_fired,pulse,was_hit]
    - *Rule:* A sustained note: you regain 1 % linh lực each second and lay Slowed Time while it plays; it ends when a hit gets past your ward or body shield.
  - `remnant-next-movement` (The Next Movement, Remnant Score (Tàn Phổ Tấu Tiếp), from `tech:shao-remnant-score`) — `elem/wood` tags=[song,soul,wood,shao] cd=3s cost=0.04 c_art=0.7 | Mechs: counters=[remnant_movement,remnant_ready_8]; triggers=[art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired]
    - *Rule:* Each firing plays the Remnant Score's next movement, 1 to 7, each with its own small rule: 1 one Slowed Time; 2 you regain 2 % linh lực; 3 three Poison stacks; 4 two Slowed Time; 5 heals you 3 %; 6 four Stagnation; 7 the foe's slowest-ready art is delayed 1 s. Thorn Lullaby and Dawn Clouds are passages of the score and neither advance nor break it; any other song art fired between starts the piece again at 1. After the seventh, the next firing is the attempt at the eighth (Playing Past the Break), or the first again.
  - `fan-gust` (Fan Gust (Phiến Phong), from `base_weapon:phien`) *(base-weapon rolled)* — `phys/-` tags=[artifact] cd=2.5s cost=0.03 c_art=2.09 | Mechs: straight strike/effect
    - *Rule:* One sweep of the fan: a plain Physical hit.

### 4. Gear & Artifact Sets
- **Base `phien`** (Phiến, G3, el `hoa`, roles=weapon) | common_art=fan-gust
- **Base `dao_bao`** (Đạo Bào, G3, el `hoa`, roles=body_gear) | common_ward=Qi-Scattering Robe (Tán Khí Bào) (force:220)
- **Base `ngoc_boi`** (Ngọc Bội, G3, el `moc`, roles=necklace)
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `hoa` · **Targets (6):** 0 keystones, 6 notables
  - `notable 2493` **Phoenix Nest (Phượng Sào)**: health_regen_pct +0.4; healing_taken_pct +8
  - `notable 2463` **Phoenix Down (Phượng Nhung)**: khi_huyet_pct +6.6; healing_taken_pct +8
  - `notable 2494` **Sun Crow's Wing (Ô Dực)**: art_speed_pct +12.5 [hoa]; attack_pct +4.5 [hoa]
  - `notable 2506` **Crow Over the Sun (Kim Ô Việt Nhật)**: art_speed_pct +10 [hoa]; crit_damage_pct +20 [hoa]
  - `notable 2579` **Molten Shell (Dung Xác)**: defense_pct +5; resist_pct +112 [fire]
  - `notable 6151` **Bamboo Flute (Trúc Địch)**: linh_luc_regen_inc_pct +5; soul_res_pct +6.6
- **The Way:** canonical=`vu_dance` · facet=`Tiết Tấu (Rhythm) / Uyển Chuyển (Grace)` · unlocked=`vu_dance` · scripted=`none`
  - **Way `vu_dance` (Vũ Đạo — Nghê Thường):** Dance — The Rainbow Robe. Pulse-timed On the Beat strikes, alternating-art Spin streaks, evade-refunding Grace, evasive Sword Dance, and varied Never the Same Dance combos. (theme_stats: `art_cost_pct, art_speed_pct, attack_pct, crit_chance_pct, crit_damage_pct, element_affinity_pct, escape_pct, evade_pct, health_regen_pct, khi_huyet_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `34132.4` (Global Rank `#157`, Realm Pct `42.9%`, vs Realm Median `0.965x`) · combat_proven=`True` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`10` · mechanic_arts=`10` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, charges, counters, debuff, effects, empower, guards, heal, qi_restore, shield, split, states, statuses, steps`
- **Synergy & Coherence:** focal=`fire` (3 layers) · enabler_layers=`2` · coherence=`100.0%` (`13` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`solid`
- **Synergy Summary:** Fire · 3-layer synergy · 10 mechanic arts (8 roles) · 100% coherent · 43% realm Elo
- **Next Build Level Gaps (blocking BL8):** `lv8_named_artifacts` (gear): >=2 Named Artifacts with >=1 custom item effect/art/ward or active Set bonus effect [named=0/2, custom_mech=0/1 (item=0, set_eff=0)]; `lv8_deep_dao_do` (dao): Deep Đạo Đồ plan (tree.targets >=6 AND keystones >=1) [targets=6/6, keystones=0/1]; `lv8_cross_layer_synergy` (gear): Cross-layer synergy (enabler_layers >=4, focal_layers >=3, synergy_coherence >=0.80) [enablers=2/4, focal=fire(3/3L), coh=100%]

---

## #41 — Vệ Tinh Hàn (衛星寒) [`ve_tinh_han`] · Group: `flagship_heroine`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 1) · Age 340y · Sex `F` · Tier `A` · HEROINE · CL `8` / BL `7`
- **Name Gloss:** Star-Frost Sentinel — bright dipper light holding winter law steady
- **Sect / Rank / Role:** Thiên Xu Tông (trung/great; Sect of the Heavenly Pivot) | Rank: truong_lao | Role: Radiant Starlight-and-Law Sword-Scribe of Bắc Thần Điện; drafts Compact decrees by starlight and adjudicates cross-sect sword duels under Từ Nhật Minh's eclipse watch
- **Wants:** To keep Thiên Xu Tông's Compact law clear as starlight rather than buried beneath secretive mountain politics — and to meet one person who sees past her unbending Sword-Scribe mantle to the quiet woman keeping lonely night watches.
- **Secret:** Once a season she climbs Thái Nhất Phong at midnight to leave warm pine-nut cakes on Quản Hoài Sơn's stone bench and plays slow frontier melodies on a pocket jade reed-pipe, terrified that admitting how deeply three centuries of imperial duty have hollowed her nights would cast doubt on Bắc Thần Điện's judgment.
- **Authored Build Thesis (`build_note`):** Draws clean starlight sword-lines out of Bắc Thần Điện's decrees: weighs every feint first, then cuts through shadow with unhurried Light-Metal precision.
- **Traits:** `personality`: Calm: qi_deviation_pct -2.4; status_resist_pct -6; Just: tam_ma_resist_pct +1.6; stealth -1.6; Cautious: evade_pct +1.6; khi_huyet_pct -4 | `calling`: Strategist: escape_pct +1.2; cultivation_speed_pct -0.5 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Scholar's child: Grew up among books and examinations; reads old script. (than_thuc_pct +4) | `talent`: Beautiful (T2): Charm (mị lực) gift. (mi_luc +12); Deep (T2): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +12; soul_res_pct +6) | `path`: Sword heart: Has become one with the sword; thinks in cuts. (attack_pct +6 [sword]; crit_chance_pct +3) | `lifestyle`: Calligrapher: Writes a hand that holds intent; talismans come easy. (than_thuc_pct +3) | `coping`: Cold detachment: Copes by feeling nothing at all; people notice. (tam_ma_resist_pct +4; mi_luc -5)

### 2. Stats & Foundation
- **Archetype:** `kiem_tu` · **Root Elements:** kim:82, tho:58 · **Variant Roots:** quang:78
- **Thiên Phú (6 stats):** ngo_tinh:84, can_cot:68, than_hon:82, khi_van:74, dao_tam:88, mi_luc:84
- **Skills:** tran_phap:6

### 3. Techniques & Unlocked Combat Arts
- **MAIN `heavenly-pivot-true-canon`** — Heavenly Pivot True Canon (Thiên Xu Chân Kinh) (Tier 3, Layer 12/15) | Passives/Bonuses: defense_pct +12; than_thuc_pct +12; tam_ma_resist_pct +10; stack_effect_pct +16 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; attack_pct +8 [kim]; damage_more +3 [kim]; linh_luc_regen_inc_pct +16 | Unlocks: `the-pivot-does-not-turn, mountain-stance, weigh-the-heart, north-star-writ, stone-warden-call`
  - *Tech Effect* **The Pole Draws from the Vein (Xu Cực Dẫn Mạch)**: Heavenly Pivot True Canon, a passive art from layer 4 (authored wish d8): while you are Composed, you regain 0.2 % of your maximum linh lực each second for every 3 Earth stacks (Weights) on the foe, rounded down, with no cap.
- **AUX_1 `tinh_quang_xu_kinh`** — Starlight Pivot Canon (Tinh Quang Xu Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: linh_luc_pct +10; attack_pct +7 [light]; crit_chance_pct +4 [light]; crit_damage_pct +15 [light]; pierce_pct +3; linh_luc_regen_inc_pct +6 | Unlocks: `star-plucked-lance, starlight-pivot-aegis`
- **AUX_2 `drawn-out-edge-canon`** — Drawn-Out Edge Canon (Trì Nhận Kinh) (Tier 2, Layer 10/12) | Passives/Bonuses: attack_pct +8; khi_huyet_pct +8; art_speed_pct +15 [slow]; crit_chance_pct +9 [sword]; crit_damage_pct +30 [sword]; stack_duration_pct +15 [sword] | Unlocks: `phantom-sword, coiling-thrust, flying-sword`
- **Unlocked Combat Arts (11 total):**
  - `the-pivot-does-not-turn` (The Pivot Does Not Turn (Xu Bất Chuyển), from `tech:heavenly-pivot-true-canon`) — `elem/earth` tags=[earth,formation] cd=4s cost=0.03 c_art=0 | Mechs: counters=[pivot,pivot_half]; triggers=[art_fired,pulse,hit_landed,always,art_fired,art_fired,art_fired,art_fired,art_fired]
    - *Rule:* A still stance, held as a self-state (it takes no stance slot, so it lives beside Mountain Stance). Once raised it stays for the fight: while you are Composed, the foe gains 1 Earth stack (a Weight) for 10 s every 2 s, and each hit of your companions and summons lays 1 more (once a second: the flying edges orbiting the fixed point); your Metal arts deal 4 % more for each Earth stack on the foe, with no cap. Firing a movement art ends it, and the foe keeps only half of its Earth stacks (rounded down, laid again for 10 s). Each firing counts as a formation art.
  - `mountain-stance` (Mountain Stance (Trấn Sơn Thế), from `tech:heavenly-pivot-true-canon`) — `elem/earth` tags=[earth,stance,mountain] cd=4s cost=0.03 c_art=0 | Mechs: states=[mountain]; counters=[strata]; triggers=[art_fired,was_hit,was_hit]
    - *Rule:* Toggles a stance: you strike and cast slower and take less damage, and every hit you take adds an Earth stack for 12 s and a Stratum, and is answered by a free Physical hit of 0.6 (once every 3 s). Firing it again leaves the stance.
  - `weigh-the-heart` (Weigh the Heart (Quyền Tâm), from `tech:heavenly-pivot-true-canon`) — `phys/metal` tags=[metal,judgement,heavy] cd=6s cost=0.05 c_art=3 | Mechs: triggers=[always,always,always,always,always,always,always,always,always,always,hit_landed]
    - *Rule:* A judgement art: a Metal (Physical) hit that deals 3 % more for every element stack the foe carries (Fire, Water, Earth, Metal, Wood, Ice, Thunder, Wind and Light debuff stacks: every engine element pile, no cap), then strips 2 stacks from the foe's largest buff pile (the engine's reading of "its two longest buffs"). It cannot crit; the sect says a verdict should not be lucky.
  - `north-star-writ` (North Star Writ (Bắc Thần Hịch), from `tech:heavenly-pivot-true-canon`) — `phys/metal` tags=[metal,seal,writ] cd=8s cost=0.04 c_art=1.4 | Mechs: counters=[named]; triggers=[art_fired,always,pulse]
    - *Rule:* A writ under the Pole Star's seal (a seal art): a Metal strike that Names the foe for 8 s. While it is Named your companions and summons deal 30 % more to it, and each second it is above half its health it takes Withering for 2 s (a curse: it takes half healing).
  - `stone-warden-call` (Stone Warden Call (Thạch Vệ Triệu), from `tech:heavenly-pivot-true-canon`) — `elem/earth` tags=[earth,summon,cairn] cd=9s cost=0.08 c_art=0.8 | Mechs: steps(2); triggers=[art_fired,always,step_unlocked,step_unlocked]
    - *Rule:* Raises a stone warden for 14 s that strikes for 0.7 Physical every 3 s, 8 % faster per 3 Earth stacks you hold. Fired again with 6 Earth stacks it spends 6 for a second warden; then with 12 stacks and either 3 deep-vein arts in 10 s, under half health or a Slowed foe it spends 12 for two fast wardens and a 4 times slam.
  - `star-plucked-lance` (Star-Plucked Lance (Trích Tinh Quang Thương), from `tech:tinh_quang_xu_kinh`) — `elem/-` tags=[light,quang,pierce] cd=4s cost=0.045 c_art=2.1 | Mechs: empower(1); convert=light(100%); bypass=0.2; triggers=[hit_landed]
    - *Rule:* Condenses Trích Tinh Phong's high-ridge starlight into a piercing Light lance bypassing 20% of enemy wards. Against a Blinded foe it empowers to 1.45x force with 35% ward bypass; crits restore 2.5% max linh lực and inflict 1 Blinded stack (3 s).
  - `starlight-pivot-aegis` (Starlight Pivot Aegis (Tinh Quang Xu Thuẫn), from `tech:tinh_quang_xu_kinh`) — `elem/-` tags=[light,quang,ward] cd=6s cost=0.04 c_art=0 c_heal=0.5 | Mechs: counters=[star_aegis]; convert=light(100%); triggers=[art_fired,always,was_hit]
    - *Rule:* Raises a 5 s starlight-pivot ward that heals, cleanses 1 debuff stack, and grants +16% ward efficiency, +8% incoming damage dampening, and +6% crit chance. Taking a hit reflects a Light flare (c 0.45) that applies 1 Blinded stack (2.5 s), once per 2 s.
  - `phantom-sword` (Phantom Sword (Huyễn Ảnh Kiếm), from `tech:drawn-out-edge-canon`) — `phys/-` tags=[sword,echo,afterimage] cd=3s cost=0.04 c_art=1.2 | Mechs: steps(2); counters=[afterimage]; triggers=[hit_landed,crit,crit]
    - *Rule:* Each of its hits and each crit of yours leaves an Afterimage; on a crit with 3 Afterimages, your last art fires again at 60 % and spends them. Fired with 4 Afterimages, Flurry Stance on, or 3 Bleed on the foe it hits 1.3 times as hard; the firing after that needs 7 Afterimages and either three canon arts in one pulse, you at 40 % health or less, or Flurry on; it spends 6 Afterimages and is three cuts of 2.8 times the force.
  - `coiling-thrust` (Coiling Thrust (Triền Thương Đột), from `tech:drawn-out-edge-canon`) — `phys/-` tags=[spear,reach,coil] cd=3s cost=0.04 c_art=1.3 | Mechs: steps(2); counters=[coil]; triggers=[art_fired]
    - *Rule:* Every spear or bow art of this canon you fire adds a Coil, with no cap. With 4 Coils, 3 Slowed Time on the foe, or two canon arts fired in one pulse the thrust spends 4 Coils and hits 2.2 times as hard; the thrust after that needs 6 Coils and either 4 Slowed Time or a Nocked Arrow loosed within 3 s; it spends 6 Coils and becomes five thrusts of 3.5 times the force that lay Exposed.
  - `flying-sword` (Flying Sword (Phi Kiếm), from `tech:drawn-out-edge-canon`) — `phys/-` tags=[sword,summon,heavy] cd=8s cost=0.06 c_art=1.5 | Mechs: empower(1); counters=[afterimage]; triggers=[art_fired,hit_landed]
    - *Rule:* Strikes once, then sends out a flying sword that hits every 1.5 s for 12 s; each firing adds another sword with no cap, and sword hits leave Afterimages. With 3 Afterimages and either three canon arts in one pulse, 4 Bleed on the foe, or 10 s since the last firing, the strike hits 2.8 times as hard and sends out 2 extra swords.
  - `flying-sword-strike` (Flying Sword Strike (Phi Kiếm Trảm), from `base_weapon:phi_kiem`) *(base-weapon rolled)* — `phys/-` tags=[sword,artifact,quick] cd=2s cost=0.03 c_art=1.97 | Mechs: straight strike/effect
    - *Rule:* The sword leaves the hand and cuts: a plain quick Physical hit.

### 4. Gear & Artifact Sets
- **Base `phi_kiem`** (Phi Kiếm, G4, el `quang`, roles=weapon) | common_art=flying-sword-strike
- **Base `dao_bao`** (Đạo Bào, G4, el `kim`, roles=body_gear) | common_ward=Qi-Scattering Robe (Tán Khí Bào) (force:220)
- **Base `ngoc_boi`** (Ngọc Bội, G4, el `kim`, roles=necklace)
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `quang` · **Targets (7):** 2 keystones, 5 notables
  - **KEYSTONE `8994` Heaven's Eye (Thiên Nhãn)**: crit_chance_pct +25; attack_pct +37.5 [light] | Effect **Heaven's Eye (Thiên Nhãn)**: Your crits against an Exposed foe deal L5 +20 on that hit. Closes: your ward strength is 30 % lower. | **CLOSES (Downside):** ward strength -30 %
  - **KEYSTONE `8995` Sun That Never Sets (Bất Lạc Nhật)**: cultivation_speed_pct +13.6; lifespan_pct +6.6 | Effect **Sun That Never Sets (Bất Lạc Nhật)**: Each season you cultivate, you also gain 1 point of đạo tâm (+10 per realm). Closes: you can never conceal yourself; heart-demon resistance -30 %. | **CLOSES (Downside):** no stealth; Concealed Breath cannot be held; heart-demon resistance -30 %
  - `notable 817` **Morning Ray (Thần Hi)**: attack_pct +6 [light]; healing_pct +8
  - `notable 819` **Clear Sight (Minh Thị)**: accuracy_pct +8; attack_pct +6 [light]
  - `notable 827` **Radiance (Quang Huy)**: attack_pct +6 [light]; crit_chance_pct +4
  - `notable 6706` **Solar Breeze (Dương Phong)**: art_speed_pct +6.6; linh_luc_pct +4
  - `notable 6723` **Lingering Light (Dư Quang)**: status_duration_pct +10; linh_luc_regen_inc_pct +5
- **The Way:** canonical=`tinh` · facet=`Tinh Quang (Starlight)` · unlocked=`tinh` · scripted=`none`
  - **Way `tinh` (Tinh Đạo — Tinh Hà):** Stars — River of Stars. Carried sky formations that hold in ambushes, seven-hit Falling Star meteors, anti-evade starlight precision, and Dipper navigation. (theme_stats: `accuracy_pct, art_speed_pct, attack_pct, co_duyen_pct, crit_chance_pct, crit_damage_pct, defense_pct, escape_pct, formation_power_pct, status_resist_pct, than_thuc_pct, travel_speed_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `42834.7` (Global Rank `#71`, Realm Pct `2.5%`, vs Realm Median `0.744x`) · combat_proven=`False` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`10` · mechanic_arts=`10` · roles=`companion_summon, counter_state, debuff_status, defense_guard, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, bypass, cleanse, convert, counters, debuff, effects, empower, heal, qi_restore, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`light` (3 layers) · enabler_layers=`3` · coherence=`93.3%` (`14` matched / `1` dead) · only_tag_stripped=`0` · mimic_rating=`trap`
- **Synergy Summary:** Light · 3-layer synergy · 10 mechanic arts (8 roles) · 93% coherent · 2% realm Elo
- **Dead Scoped Mods:** `tech:drawn-out-edge-canon:art_speed_pct['slow']`
- **Next Build Level Gaps (blocking BL8):** `lv8_named_artifacts` (gear): >=2 Named Artifacts with >=1 custom item effect/art/ward or active Set bonus effect [named=0/2, custom_mech=0/1 (item=0, set_eff=0)]; `lv8_cross_layer_synergy` (gear): Cross-layer synergy (enabler_layers >=4, focal_layers >=3, synergy_coherence >=0.80) [enablers=3/4, focal=light(3/3L), coh=93%]; `lv8_combat_proven` (tactics): Combat-proven Elo (realm_elo_pct >=50% OR elo_vs_median >=0.95 OR global_rank <=5) [realm_pct=2%, vs_med=0.744x, global=#71]

---

## #42 — Bạch Ngưng Lộ (白凝露) [`bach_ngung_lo`] · Group: `flagship_heroine`

### 1. Character & Lore Context
- **Identity:** Realm `luyen_khi` (Luyện Khí stage 2) · Age 16y · Sex `F` · Tier `B` · HEROINE · CL `9` / BL `6`
- **Name Gloss:** White Congealed Dew — frost gathered on the cusp of warmth
- **Sect / Rank / Role:** Băng Tâm Các (chinh/great; Pavilion of the Ice Heart) | Rank: ngoai_mon | Role: Sixteen-year-old Ice-root prodigy of the outer gate at Hàn Giao Chử; etches frost-lattice formation diagrams on lake ice
- **Wants:** To pass the winter solstice Frost Test cleanly enough to earn First Elder Tiết Hàn Mai's instruction — and, secretly, to be told once that she does not have to freeze away every trace of warmth to hold the Pavilion's arrays together.
- **Secret:** Three nights a month she slips to a hairline steam-crack on the south ridge of Hàn Giao Chử where a side-vein of Cold Flame Vent leaks upward; using a cracked celadon tea-bowl, she freezes living steam layer by layer to learn how rime can seal heat instead of fleeing it, terrified Đỗ Sương Nhi or Viên Chước will report her for tainting her Ice root.
- **Authored Build Thesis (`build_note`):** A sixteen-year-old rime-prodigy at the outer gate: etches frost-lattice needles on lake ice and quietly studies how cold seals living heat.
- **Traits:** `personality`: Diligent: mission_income_pct +3.4; healing_taken_pct -4.8; Cautious: evade_pct +1.6; khi_huyet_pct -4; Stubborn: status_resist_pct +6; escape_pct -2.4 | `calling`: Formation master: formation_power_pct +1.2; escape_pct -1.2 | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Brilliant (T2): Comprehension (ngộ tính) gift. (ngo_tinh +12; cultivation_speed_pct +3); Keen (T1): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +6) | `path`: Frost-veined: Ice has entered the meridians; cold to the touch, slow to bleed, slow to warm to anyone. (attack_pct +5 [cold]; dan_doc_resist_pct +6; mi_luc -3) | `lifestyle`: Calligrapher: Writes a hand that holds intent; talismans come easy. (than_thuc_pct +3) | `coping`: Obsessive training: Copes by training until they bleed. (cultivation_speed_pct +3; qi_deviation_pct +3)

### 2. Stats & Foundation
- **Archetype:** `tran_su` · **Root Elements:** thuy:76 · **Variant Roots:** bang:72
- **Thiên Phú (6 stats):** ngo_tinh:78, can_cot:58, than_hon:74, khi_van:64, dao_tam:62, mi_luc:60
- **Skills:** tran_phap:3

### 3. Techniques & Unlocked Combat Arts
- **MAIN `winter-toll-canon`** — Winter Toll Canon (Đông Toán Kinh) (Tier 1, Layer 3/9) | Passives/Bonuses: linh_luc_pct +12; stack_duration_pct +12; stack_effect_pct +6; art_cost_pct -9 [seal]; art_speed_pct +6 [seal]; attack_pct +3 [cold] | Unlocks: `rime-lock-seal, deep-winter-form`
- **AUX_1 `clear-frost-breath`** — Clear Frost Breathing Primer (Thanh Sương Thổ Nạp Quyết) (Tier 0, Layer 6/6) | Passives/Bonuses: attack_pct +4 [cold]; art_speed_pct +4 [cold]; linh_luc_regen_inc_pct +6 | Unlocks: `frost-breath-palm`
- **Unlocked Combat Arts (4 total):**
  - `rime-lock-seal` (Rime-Lock Seal (Sương Tỏa Ấn), from `tech:winter-toll-canon`) — `elem/ice` tags=[cold,seal,toll] cd=5s cost=0.04 c_art=1.1 | Mechs: steps(2); statuses=[heavy_breath(4s)]; counters=[frost]; triggers=[hit_landed,art_fired]
    - *Rule:* A seal strike that reads your Ice stacks on the foe: each full 10 adds a Heavy Breath curse (their art costs up 25 %, two at most). Fired again with 10 Ice stacks, a cursed foe or two arts of its canon this pulse it locks harder and delays their slowest art; a third firing with 15 Ice stacks on the foe and either two Heavy Breath or a Shatter Palm within 3 s eats 10 stacks and delays every art.
  - `deep-winter-form` (Deep Winter Form (Thâm Đông Thế), from `tech:winter-toll-canon`) — `elem/ice` tags=[cold,stance,form] cd=4s cost=0.03 c_art=0 | Mechs: empower(1); states=[deep-winter]; counters=[frost]; triggers=[art_fired,hit_landed,pulse,empowered]
    - *Rule:* Firing it enters or leaves the Deep Winter: inside you cast 20 % slower and resist 20 points more, every hit you land (basic attacks too) lays 2 Ice stacks for 8 s, and you gain a Frost each pulse. Leaving with 5 Frost, 15 Ice stacks on the foe or half health or less is a thaw break: one big cold hit and 10 more Ice stacks.
  - `frost-breath-palm` (Frost-Breath Palm (Sương Tức Chưởng), from `tech:clear-frost-breath`) — `elem/water` tags=[cold,palm] cd=3s cost=0.03 c_art=1.5 | Mechs: triggers=[hit_landed]
    - *Rule:* A slow palm that breathes out cold: a light Cold hit that delays the foe's next ready art by 0.5 s.
  - `needle-rain` (Needle Rain (Châm Vũ), from `base_weapon:cham`) *(base-weapon rolled)* — `phys/metal` tags=[metal,needle,split] cd=8s cost=0.05 c_art=0.35 | Mechs: statuses=[bleed(4s)]; split=[0.2, 0.2, 0.2, 0.2, 0.2, 0.2]; triggers=[crit]
    - *Rule:* Throws 6 needles of a fifth of the hit each, and every needle rolls its own crit and lays Bleed. Each crit needle also lays a Metal debuff stack (+1.8 % Physical damage taken) for 8 s.

### 4. Gear & Artifact Sets
- **Base `cham`** (Châm, G1, el `bang`, roles=weapon) | common_art=needle-rain
- **Base `ngoc_boi`** (Ngọc Bội, G1, el `thuy`, roles=necklace)
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `bang` · **Targets (3):** 0 keystones, 3 notables
  - `notable 765` **Still Ice (Tĩnh Băng)**: ngo_tinh +0.8; resist_pct +150 [cold]
  - `notable 768` **Frost Seed (Sương Chủng)**: attack_pct +8 [bang]; stack_effect_pct +20 [bang, debuff]
  - `notable 5227` **Frost Shield (Hàn Thuẫn)**: resist_pct +150 [cold]; defense_pct +4
- **The Way:** canonical=`suong` · facet=`Ngưng Sương (Condensed Rime)` · unlocked=`-` · scripted=`none`
  - **Way `suong` (Sương Đạo — Ngân Sương Ngưng Cốt):** Way of Hoarfrost. Brittle hoarfrost chill slowing fast strikes, shattering exposed guards, and freezing incoming blows. (theme_stats: `accuracy_pct, block_rating, crit_damage_pct, defense_pct, pierce_pct, resist_pct, status_duration_pct, status_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `1214.2` (Global Rank `#950`, Realm Pct `95.3%`, vs Realm Median `-`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`3` · mechanic_arts=`3` · roles=`counter_state, debuff_status, reserve_tempo, setup_combo, strike` · distinct_mechanics=`counters, debuff, effects, empower, states, statuses, steps`
- **Synergy & Coherence:** focal=`ice` (3 layers) · enabler_layers=`1` · coherence=`100.0%` (`7` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`partial`
- **Synergy Summary:** Ice · 3-layer synergy · 3 mechanic arts (5 roles) · 100% coherent · 95% realm Elo
- **Next Build Level Gaps (blocking BL7):** `lv7_mechanic_kit` (techniques): Mechanic-rich active kit (mechanic_arts >=4, combat_roles >=4, distinct_mechanics >=4) [mech=3/4, roles=5/4, dmech=7/4]; `lv7_synergy_pillars` (gear): >=2 of 5 synergy engine pillars (set/custom artifacts, keystone route, active/scripted Way, 3-tech kit, thesis+route) [0/2 pillars (none)]

---

## #43 — Triệu Xích Hà (趙赤霞) [`trieu_xich_ha`] · Group: `flagship_heroine`

### 1. Character & Lore Context
- **Identity:** Realm `luyen_khi` (Luyện Khí stage 2) · Age 17y · Sex `F` · Tier `A` · HEROINE · CL `8` / BL `6`
- **Name Gloss:** Crimson Dusk — sparks struck from an old sunset-blade buried in cold ash
- **Sect / Rank / Role:** Lạc Hà Tông (trung/great; Sect of the Drifting Sunset Clouds) | Rank: noi_mon | Role: Seventeen-year-old fiery twilight-cloud sword prodigy of Lạc Hà Tông; obsessed with reviving the sect's forgotten Seventh Dusk-Sword Stance from pre-migration scroll fragments
- **Wants:** To master the Seventh Dusk-Sword Stance cleanly in open challenge before Lạc Hà's counting houses trade away the last of the sect's old martial pride — and to find a companion bold enough to stand shoulder-to-shoulder against her full flame without flinching or pulling their stroke.
- **Secret:** Three times a week she sneaks down to the abandoned old smelting terrace beneath Lạc Hà's mountain bridge where Nhan Tề Phi's rusted iron markers were dumped after the war; she practices the forbidden Seventh Stance by cutting falling red maple leaves before they touch water, terrified Tô Vãn Chiếu will trade her martial seat for a caravan charter.
- **Authored Build Thesis (`build_note`):** Fiery twilight-cloud sword prodigy: sparks Metal sword-qi with blazing Fire flares to shatter cautious defenses.
- **Traits:** `personality`: Brave: khi_huyet_pct +4; evade_pct -1.6; Impatient: travel_speed_pct +8; cultivation_speed_pct -1; Honest: tam_ma_resist_pct +1.6; stealth -1.6 | `calling`: Duelist: evade_pct +0.8; tam_ma_resist_pct -0.8 | `upbringing`: Sect-raised: Taken in as a child; the sect is the only home they know. (cultivation_speed_pct +3) | `talent`: Brilliant (T2): Comprehension (ngộ tính) gift. (ngo_tinh +12; cultivation_speed_pct +3); Comely (T1): Charm (mị lực) gift. (mi_luc +6) | `path`: Fire-tempered: Fire runs hot in them: quick temper, quick pulse, quick hand. (attack_pct +5 [fire]; art_speed_pct +3); Sword heart: Has become one with the sword; thinks in cuts. (attack_pct +6 [sword]; crit_chance_pct +3) | `lifestyle`: Duel-seeker: Travels to fight the strong; collects defeats as gladly as wins. (attack_pct +2) | `coping`: Obsessive training: Copes by training until they bleed. (cultivation_speed_pct +3; qi_deviation_pct +3)

### 2. Stats & Foundation
- **Archetype:** `kiem_tu` · **Root Elements:** hoa:76, kim:68, tho:42 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:80, can_cot:74, than_hon:72, khi_van:78, dao_tam:76, mi_luc:82
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `red-sun-scripture`** — Red Sun Scripture (Xích Nhật Kinh) (Tier 1, Layer 4/9) | Passives/Bonuses: linh_luc_pct +12; art_speed_pct +10 [fire]; damage_more +3 [fire]; stack_effect_pct +8; art_cost_pct -8 [fire]; stack_duration_pct +4 | Unlocks: `brazier-form, flint-volley, furnace-heart`
- **AUX_1 `afterimage-sword-canon`** — Afterimage Sword Canon (Tàn Ảnh Kiếm Kinh) (Tier 2, Layer 3/12) | Passives/Bonuses: attack_pct +10; khi_huyet_pct +10; crit_chance_pct +9 [sword]; crit_damage_pct +30 [sword]; art_speed_pct +10; status_duration_pct +15 | Unlocks: `flurry-stance, phantom-sword`
- **Unlocked Combat Arts (6 total):**
  - `brazier-form` (Brazier Form (Lô Hỏa Thế), from `tech:red-sun-scripture`) — `elem/fire` tags=[fire,buff,stance] cd=6s cost=0.03 c_art=0 | Mechs: states=[brazier]; triggers=[art_fired,was_hit,tick_dealt]
    - *Rule:* Toggles Brazier Form: 15 % more damage, 8 % less damage taken and 15 % slower arts, but Ember Rain is suppressed. In the form every hit you take lays 2 Burn stacks on the attacker, and each Burn tick you deal mends you a little.
  - `flint-volley` (Flint Volley (Đả Thạch Liên Hỏa), from `tech:red-sun-scripture`) — `elem/fire` tags=[fire,palm,quick] cd=9s cost=0.03 c_art=1 | Mechs: debuff=2stk/6s; steps(1); charges=3; triggers=[art_fired]
    - *Rule:* Holds 3 charges: each firing is a Fire hit that lays 2 Burn stacks for 6 s, and a spent charge refires after the minimum cooldown. Every quick Fire art you fire quickens all your arts by 4 % for 3 s, stacking. With 6 Fire buff stacks or 15 Burn on the foe, and another Red Sun art fired in the last 3 s, the firing becomes a Flashfire: four hits at nine tenths strength, spending up to 6 of your Fire buff stacks.
  - `furnace-heart` (Furnace Heart (Lô Tâm Tích Nhiệt), from `tech:red-sun-scripture`) — `elem/fire` tags=[fire,seal,heat] cd=4s cost=0.04 c_art=1.5 | Mechs: steps(1); counters=[heat]; triggers=[hit_landed,art_fired,always]
    - *Rule:* Every Fire hit you land builds 1 Heat and this art builds 3 (no cap; Heat fades slowly), and each Heat adds 1 % more Fire damage. When you have 4 Heat and either the foe has 15 Burn stacks or you fired two arts of the Red Sun Scripture within 3 s, this art vents: it hits two and a half times as hard, burns off up to 60 Burn stacks as Fire free hits (each stack burnt is one more free hit, no cap) and spends 4 Heat.
  - `flurry-stance` (Flurry Stance (Loạn Đao Thế), from `tech:afterimage-sword-canon`) — `phys/-` tags=[saber,stance] cd=4s cost=0.03 c_art=1.2 | Mechs: states=[flurry]; triggers=[art_fired]
    - *Rule:* Firing it enters Flurry, firing it again leaves it. In Flurry your basic attack is 25 % faster, hits a tenth harder and returns linh lực, but your plain sword and broad saber arts are suppressed.
  - `phantom-sword` (Phantom Sword (Huyễn Ảnh Kiếm), from `tech:afterimage-sword-canon`) — `phys/-` tags=[sword,echo,afterimage] cd=3s cost=0.04 c_art=1.2 | Mechs: steps(2); counters=[afterimage]; triggers=[hit_landed,crit,crit]
    - *Rule:* Each of its hits and each crit of yours leaves an Afterimage; on a crit with 3 Afterimages, your last art fires again at 60 % and spends them. Fired with 4 Afterimages, Flurry Stance on, or 3 Bleed on the foe it hits 1.3 times as hard; the firing after that needs 7 Afterimages and either three canon arts in one pulse, you at 40 % health or less, or Flurry on; it spends 6 Afterimages and is three cuts of 2.8 times the force.
  - `flying-sword-strike` (Flying Sword Strike (Phi Kiếm Trảm), from `base_weapon:phi_kiem`) *(base-weapon rolled)* — `phys/-` tags=[sword,artifact,quick] cd=2s cost=0.03 c_art=1.97 | Mechs: straight strike/effect
    - *Rule:* The sword leaves the hand and cuts: a plain quick Physical hit.

### 4. Gear & Artifact Sets
- **Base `phi_kiem`** (Phi Kiếm, G1, el `hoa`, roles=weapon) | common_art=flying-sword-strike
- **Base `ngoc_boi`** (Ngọc Bội, G1, el `kim`, roles=necklace)
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `hoa` · **Targets (3):** 0 keystones, 3 notables
  - `notable 695` **First Spark (Toại Hỏa)**: than_hon +1.33; art_speed_pct +10 [hoa]
  - `notable 700` **Fire Root (Hỏa Căn)**: attack_pct +6 [hoa]; resist_pct +150 [fire]
  - `notable 693` **Fire Start (Hỏa Khởi)**: than_hon +1.33; attack_pct +6 [hoa]
- **The Way:** canonical=`kiem` · facet=`Xích Hà Kiếm (Crimson Dusk Sword)` · unlocked=`-` · scripted=`none`
  - **Way `kiem` (Kiếm Đạo — Kiếm Tâm Thông Minh):** The Sword — a Sword Heart, Clear and Bright. Precision blades, flying swords, cold steel, edge body, and unmoving sword intent. (theme_stats: `accuracy_pct, art_cost_pct, art_speed_pct, artifact_attack_pct, attack_pct, block_rating, body_shield_pct, crit_chance_pct, crit_damage_pct, khi_huyet_pct, pierce_pct, soul_res_pct, tam_ma_resist_pct, than_thuc_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `-418.1` (Global Rank `#991`, Realm Pct `91.0%`, vs Realm Median `-`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`5` · mechanic_arts=`5` · roles=`counter_state, debuff_status, reserve_tempo, setup_combo, strike, sustain_cleanse` · distinct_mechanics=`charges, counters, debuff, effects, heal, states, steps`
- **Synergy & Coherence:** focal=`fire` (3 layers) · enabler_layers=`1` · coherence=`100.0%` (`8` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`partial`
- **Synergy Summary:** Fire · 3-layer synergy · 5 mechanic arts (6 roles) · 100% coherent · 91% realm Elo
- **Next Build Level Gaps (blocking BL7):** `lv7_synergy_pillars` (gear): >=2 of 5 synergy engine pillars (set/custom artifacts, keystone route, active/scripted Way, 3-tech kit, thesis+route) [0/2 pillars (none)]

---

## #44 — Tạ Thanh Loan (謝青鸞) [`ta_thanh_loan`] · Group: `flagship_heroine`

### 1. Character & Lore Context
- **Identity:** Realm `truc_co` (Trúc Cơ stage 2) · Age 128y · Sex `F` · Tier `A` · CL `6` / BL `6`
- **Name Gloss:** The blue luan bird, messenger of the immortals
- **Sect / Rank / Role:** Bách Vũ Các (chinh/minor; Pavilion of the Hundred Feathers) | Rank: tong_chu | Role: A founder (1110) and head of Bách Vũ Các; raises the palace's post birds and gathers the feathers for its fans
- **Wants:** The palace's writs carried on the pavilion's birds, and the pavilion counted among the palace's halls rather than its servants.
- **Secret:** In a hidden loft she has nine red-crested writ birds, hatched from eggs her nephew carried out of the Wutong aviary without Vu Ngô Đồng's leave. In 1199 he wrung the neck of the Court's breeding hen to take the last clutch, and the basket came lined with the hen's down; Tạ burned it and told her sister the eggs were Vu's gift. She is taking the nine to the Fire Court anyway, and she has promised Ổ the writ loft for his silence, over the girl who raised the birds.
- **Authored Build Thesis (`build_note`):** The bird mother: three bonded birds, a whistle, and a fan of moulted feathers.
- **Traits:** `personality`: Ambitious: cultivation_speed_pct +1; tam_ma_resist_pct -1.6; Gregarious: travel_speed_pct +8; stealth -1.6; Callous: tam_ma_resist_pct +1.6; healing_pct -4.8 | `calling`: Beast tamer: companion_health_pct +3; mi_luc -1.2 | `upbringing`: Wild-raised: Raised by hunters or beasts in the wilds; reads tracks before letters. (companion_health_pct +6; travel_speed_pct +4) | `talent`: Deep (T2): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +12; soul_res_pct +6) | `path`: Beast-bonded: Shares a life-bond with a spirit beast; feels its hurt. (companion_health_pct +12) | `lifestyle`: Collector: Hoards rare treasures, manuals or curios; will trade a favour for one. (co_duyen_pct +3)
- **Owned Spirit Beasts:** Tiểu Loan (`tieu_loan`, blue luan (thanh loan), truc_co s0, strikes=moc, power_share=0.5): First of the three bonded birds that All Birds Bow (bvc-bird-mother) counts; Call of the Luan (bvc-blue-luan-whistle) answers through it. ; Quế Tước (`que_tuoc`, cinnamon-wood spirit sparrow, luyen_khi s3, strikes=moc, power_share=0.5): Second of the three bonded birds (bvc-bird-mother). ; Mặc Vũ (`mac_vu`, black spirit drongo, luyen_khi s2, strikes=hoa, power_share=0.5): Third of the three bonded birds (bvc-bird-mother); the one that dives first.

### 2. Stats & Foundation
- **Archetype:** `linh_thuc_su` · **Root Elements:** moc:64, hoa:50 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:62, can_cot:54, than_hon:68, khi_van:56, dao_tam:52, mi_luc:66
- **Skills:** linh_thuc:4

### 3. Techniques & Unlocked Combat Arts
- **MAIN `roosting-branch-canon`** — Roosting Branch Canon (Thê Chi Kinh) (Tier 1, Layer 8/9) | Passives/Bonuses: khi_huyet_pct +12; attack_pct +5 [moc]; attack_pct +6 [companion]; stack_effect_pct +8 [moc, debuff]; stack_duration_pct +10 [moc, debuff]; health_regen_inc_pct +8; healing_pct +4 | Unlocks: `loose-the-flock, under-the-wing`
- **AUX_1 `moulted-feather-fan`** — Moulted Feather Fan (Thoái Vũ Phiến Quyết) (Tier 1, Layer 6/9) | Passives/Bonuses: attack_pct +8; attack_pct +6 [hoa]; art_speed_pct +8 [hoa]; stack_effect_pct +10 [hoa, debuff]; stack_duration_pct +12 [hoa, debuff]; crit_chance_pct +4 [hoa] | Unlocks: `shed-feathers-burn`
  - *Tech Effect* **Hundred-Feather Fan**: Moulted Feather Fan (passive art, layer 2): for each different feather kind in the holder's fan (counted by item grade), her Fire stacks last a little longer.
- **Unlocked Combat Arts (3 total):**
  - `loose-the-flock` (Loose the Flock (Phóng Quần), from `tech:roosting-branch-canon`) — `elem/wood` tags=[wood,bird,quick] cd=4s cost=0.04 c_art=1.4 | Mechs: empower(2); counters=[luan_flock]; split=[0.5, 0.5]; triggers=[hit_landed,art_fired]
    - *Rule:* Sends her bonded birds at the foe: 2 quick Wood strikes (3 at layer 4+, 4 at layer 7+), each laying 1 Wood stack for 8 s when it lands. Answered by Call of the Luan, one more bird strikes alongside them.
  - `under-the-wing` (Under the Wing (Dực Hạ), from `tech:roosting-branch-canon`) — `elem/wood` tags=[wood,bird,ward] cd=5s cost=0.03 c_art=0 | Mechs: counters=[wing_decoy]; triggers=[art_fired,decoy_struck]
    - *Rule:* One bird shields you and takes your next hit (1 decoy); when it is struck, the bird returns to the branch to heal you for 5 % of your maximum health.
  - `shed-feathers-burn` (Shed Feathers Burn (Thoái Vũ Phần), from `tech:moulted-feather-fan`) — `elem/fire` tags=[fire,fan,feather,split] cd=4.5s cost=0.04 c_art=1.5 | Mechs: split=[0.25, 0.25, 0.25, 0.25]; triggers=[hit_landed]
    - *Rule:* A fan stroke that throws 4 burning feathers in a cone; each Fire hit that lands lays 1 Fire stack for 6 s.

### 4. Gear & Artifact Sets
- **Named `bvc-blue-luan-whistle`** — Blue Luan Whistle (Thanh Loan Địch) (G3, base `cam`, el `moc`, fam `wood`) [unique, holder=ta_thanh_loan(MATCH)] | Mods: attack_pct +16 [moc]; art_speed_pct +10 [moc]; than_thuc_pct +6; khi_huyet_pct +8
  - *Item Effect* **Call of the Luan**: Blue Luan Whistle: once per fight when your health falls to 80 % or below, your bonded birds answer the whistle: you regain 8 % of your maximum health (companions have no HP in Combat rule 19, so the shared roosting meridian heals the holder) and your next Loose the Flock sends one more bird.
- **Named `bvc-moulted-feather-fan`** — Fan of Moulted Feathers (Thoái Vũ Phiến) (G2, base `phien`, el `hoa`, fam `fire`) [unique, holder=ta_thanh_loan(MATCH)] | Mods: attack_pct +12 [fire]; attack_pct +8 [companion]; art_speed_pct +6 [fire]; linh_luc_pct +4
- **Artifact Sets (Active & Partial):**
  - **The Bird Mother (Điểu Mẫu)** (`bvc-bird-mother`, 2/2 — COMPLETE) | Equipped: `bvc-blue-luan-whistle, bvc-moulted-feather-fan`
    - *Unlocked (2pc):* attack_pct +8 [companion]; linh_luc_regen_inc_pct +6 | Effect **All Birds Bow (Bách Điểu Triều)**: The Bird Mother, full set (2 pieces): each time your bird companions strike a foe, your next fan art throws one more feather (a free Fire hit of 0.375 and 1 Fire stack per feather). When three bird companion strikes land in 2 s, the foe gains 2 Slowed Time stacks.
    - *Set Story:* The whistle from the bird she took her name from and the fan of her flock's feathers. She wears both. The pavilion says the set is the flock's and she only carries it.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `moc` · **Targets (6):** 0 keystones, 6 notables
  - `notable 6487` **Beast Pen (Thú Lan)**: companion_health_pct +15; companion_power_pct +10
  - `notable 6491` **Beast Claw (Thú Trảo)**: attack_pct +6 [companion]; companion_speed_pct +15
  - `notable 6537` **Spirit Lantern (Linh Đăng)**: companion_health_pct +15; attack_pct +6 [companion]
  - `notable 6547` **Carved Faces (Khắc Diện)**: attack_pct +6 [companion]; companion_speed_pct +15
  - `notable 6552` **Ancestor Beast (Tổ Thú)**: companion_health_pct +15; khi_huyet_pct +6.6
  - `notable 1457` **Wood and Fire (Mộc Hỏa)**: attack_pct +6 [moc]; attack_pct +6 [hoa]
- **The Way:** canonical=`-` · facet=`-` · unlocked=`-` · scripted=`none`

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `19810.0` (Global Rank `#348`, Realm Pct `84.3%`, vs Realm Median `1.552x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`3` · mechanic_arts=`3` · roles=`companion_summon, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`counters, debuff, effects, empower, heal, split, statuses, summon`
- **Synergy & Coherence:** focal=`fire` (5 layers) · enabler_layers=`3` · coherence=`100.0%` (`20` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`partial`
- **Synergy Summary:** Fire · 5-layer synergy · 3 mechanic arts (8 roles) · 100% coherent · 84% realm Elo
- **Next Build Level Gaps (blocking BL7):** `lv7_mechanic_kit` (techniques): Mechanic-rich active kit (mechanic_arts >=4, combat_roles >=4, distinct_mechanics >=4) [mech=3/4, roles=8/4, dmech=8/4]

---

## #45 — Tô Dưỡng Chi (蘇養之) [`to_duong_chi`] · Group: `flagged_trap`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 2) · Age 535y · Sex `F` · Tier `A` · CL `5` / BL `7`
- **Name Gloss:** Nurtures the straight standard
- **Sect / Rank / Role:** Thiên Xu Tông (trung/great; Sect of the Heavenly Pivot) | Rank: thai_thuong | Role: Grand Elder of Xu Trụ Phong; keeper of the seven stone columns carved with the Dipper Handle Canon
- **Wants:** To see the next head of the Pivot earn confirmation by sword-straight conduct rather than backroom bargaining.
- **Secret:** She has quietly drilled both Doãn Hi Hòa and Công Tôn Duẫn before the seven columns without telling either that she tests the other, waiting to see which one holds their stance when pressed.
- **Authored Build Thesis (`build_note`):** Grand Elder of the carved columns: razor-pure Metal swordcraft built on patience and unyielding precision.
- **Traits:** `personality`: Calm: qi_deviation_pct -2.4; status_resist_pct -6; Diligent: mission_income_pct +3.4; healing_taken_pct -4.8; Honest: tam_ma_resist_pct +1.6; stealth -1.6 | `calling`: Teacher: healing_pct +2.4; cultivation_speed_pct -0.5 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Scholar's child: Grew up among books and examinations; reads old script. (than_thuc_pct +4) | `talent`: Brilliant (T2): Comprehension (ngộ tính) gift. (ngo_tinh +12; cultivation_speed_pct +3); Deep (T2): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +12; soul_res_pct +6) | `path`: Sword heart: Has become one with the sword; thinks in cuts. (attack_pct +6 [sword]; crit_chance_pct +3); Long-secluded: Spent decades in closed-door cultivation; deep, out of date, awkward. (cultivation_speed_pct +4; mi_luc -4) | `lifestyle`: Born teacher: Cannot see talent without wanting to shape it. (cultivation_speed_pct +1)

### 2. Stats & Foundation
- **Archetype:** `kiem_tu` · **Root Elements:** kim:88, tho:76 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:88, can_cot:72, than_hon:86, khi_van:68, dao_tam:88, mi_luc:70
- **Skills:** tran_phap:7

### 3. Techniques & Unlocked Combat Arts
- **MAIN `heavenly-pivot-true-canon`** — Heavenly Pivot True Canon (Thiên Xu Chân Kinh) (Tier 3, Layer 13/15) | Passives/Bonuses: defense_pct +12; than_thuc_pct +12; tam_ma_resist_pct +10; stack_effect_pct +16 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; attack_pct +8 [kim]; damage_more +3 [kim]; linh_luc_regen_inc_pct +16 | Unlocks: `the-pivot-does-not-turn, mountain-stance, weigh-the-heart, north-star-writ, stone-warden-call`
  - *Tech Effect* **The Pole Draws from the Vein (Xu Cực Dẫn Mạch)**: Heavenly Pivot True Canon, a passive art from layer 4 (authored wish d8): while you are Composed, you regain 0.2 % of your maximum linh lực each second for every 3 Earth stacks (Weights) on the foe, rounded down, with no cap.
- **AUX_1 `drawn-out-edge-canon`** — Drawn-Out Edge Canon (Trì Nhận Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: attack_pct +8; khi_huyet_pct +8; art_speed_pct +15 [slow]; crit_chance_pct +9 [sword]; crit_damage_pct +30 [sword]; stack_duration_pct +15 [sword] | Unlocks: `phantom-sword, coiling-thrust, flying-sword`
- **AUX_2 `hundred-blades-canon`** — Hundred-Blades Canon (Bách Nhận Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: linh_luc_pct +12; damage_more +3 [kim]; stack_duration_pct +10 [kim]; status_duration_pct +15 [curse]; crit_chance_pct +4 [kim]; art_speed_pct +7 [kim] | Unlocks: `needle-rain, flying-blade-retinue, sundering-wedge`
- **Unlocked Combat Arts (12 total):**
  - `the-pivot-does-not-turn` (The Pivot Does Not Turn (Xu Bất Chuyển), from `tech:heavenly-pivot-true-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `elem/earth` tags=[earth,formation] cd=4s cost=0.03 c_art=0 | Mechs: counters=[pivot,pivot_half]; triggers=[art_fired,pulse,hit_landed,always,art_fired,art_fired,art_fired,art_fired,art_fired]
    - *Rule:* A still stance, held as a self-state (it takes no stance slot, so it lives beside Mountain Stance). Once raised it stays for the fight: while you are Composed, the foe gains 1 Earth stack (a Weight) for 10 s every 2 s, and each hit of your companions and summons lays 1 more (once a second: the flying edges orbiting the fixed point); your Metal arts deal 4 % more for each Earth stack on the foe, with no cap. Firing a movement art ends it, and the foe keeps only half of its Earth stacks (rounded down, laid again for 10 s). Each firing counts as a formation art.
  - `mountain-stance` (Mountain Stance (Trấn Sơn Thế), from `tech:heavenly-pivot-true-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `elem/earth` tags=[earth,stance,mountain] cd=4s cost=0.03 c_art=0 | Mechs: states=[mountain]; counters=[strata]; triggers=[art_fired,was_hit,was_hit]
    - *Rule:* Toggles a stance: you strike and cast slower and take less damage, and every hit you take adds an Earth stack for 12 s and a Stratum, and is answered by a free Physical hit of 0.6 (once every 3 s). Firing it again leaves the stance.
  - `weigh-the-heart` (Weigh the Heart (Quyền Tâm), from `tech:heavenly-pivot-true-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `phys/metal` tags=[metal,judgement,heavy] cd=6s cost=0.05 c_art=3 | Mechs: triggers=[always,always,always,always,always,always,always,always,always,always,hit_landed]
    - *Rule:* A judgement art: a Metal (Physical) hit that deals 3 % more for every element stack the foe carries (Fire, Water, Earth, Metal, Wood, Ice, Thunder, Wind and Light debuff stacks: every engine element pile, no cap), then strips 2 stacks from the foe's largest buff pile (the engine's reading of "its two longest buffs"). It cannot crit; the sect says a verdict should not be lucky.
  - `north-star-writ` (North Star Writ (Bắc Thần Hịch), from `tech:heavenly-pivot-true-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `phys/metal` tags=[metal,seal,writ] cd=8s cost=0.04 c_art=1.4 | Mechs: counters=[named]; triggers=[art_fired,always,pulse]
    - *Rule:* A writ under the Pole Star's seal (a seal art): a Metal strike that Names the foe for 8 s. While it is Named your companions and summons deal 30 % more to it, and each second it is above half its health it takes Withering for 2 s (a curse: it takes half healing).
  - `stone-warden-call` (Stone Warden Call (Thạch Vệ Triệu), from `tech:heavenly-pivot-true-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `elem/earth` tags=[earth,summon,cairn] cd=9s cost=0.08 c_art=0.8 | Mechs: steps(2); triggers=[art_fired,always,step_unlocked,step_unlocked]
    - *Rule:* Raises a stone warden for 14 s that strikes for 0.7 Physical every 3 s, 8 % faster per 3 Earth stacks you hold. Fired again with 6 Earth stacks it spends 6 for a second warden; then with 12 stacks and either 3 deep-vein arts in 10 s, under half health or a Slowed foe it spends 12 for two fast wardens and a 4 times slam.
  - `phantom-sword` (Phantom Sword (Huyễn Ảnh Kiếm), from `tech:drawn-out-edge-canon`) — `phys/-` tags=[sword,echo,afterimage] cd=3s cost=0.04 c_art=1.2 | Mechs: steps(2); counters=[afterimage]; triggers=[hit_landed,crit,crit]
    - *Rule:* Each of its hits and each crit of yours leaves an Afterimage; on a crit with 3 Afterimages, your last art fires again at 60 % and spends them. Fired with 4 Afterimages, Flurry Stance on, or 3 Bleed on the foe it hits 1.3 times as hard; the firing after that needs 7 Afterimages and either three canon arts in one pulse, you at 40 % health or less, or Flurry on; it spends 6 Afterimages and is three cuts of 2.8 times the force.
  - `coiling-thrust` (Coiling Thrust (Triền Thương Đột), from `tech:drawn-out-edge-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `phys/-` tags=[spear,reach,coil] cd=3s cost=0.04 c_art=1.3 | Mechs: steps(2); counters=[coil]; triggers=[art_fired]
    - *Rule:* Every spear or bow art of this canon you fire adds a Coil, with no cap. With 4 Coils, 3 Slowed Time on the foe, or two canon arts fired in one pulse the thrust spends 4 Coils and hits 2.2 times as hard; the thrust after that needs 6 Coils and either 4 Slowed Time or a Nocked Arrow loosed within 3 s; it spends 6 Coils and becomes five thrusts of 3.5 times the force that lay Exposed.
  - `flying-sword` (Flying Sword (Phi Kiếm), from `tech:drawn-out-edge-canon`) — `phys/-` tags=[sword,summon,heavy] cd=8s cost=0.06 c_art=1.5 | Mechs: empower(1); counters=[afterimage]; triggers=[art_fired,hit_landed]
    - *Rule:* Strikes once, then sends out a flying sword that hits every 1.5 s for 12 s; each firing adds another sword with no cap, and sword hits leave Afterimages. With 3 Afterimages and either three canon arts in one pulse, 4 Bleed on the foe, or 10 s since the last firing, the strike hits 2.8 times as hard and sends out 2 extra swords.
  - `needle-rain` (Needle Rain (Châm Vũ), from `tech:hundred-blades-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `phys/metal` tags=[metal,needle,split] cd=8s cost=0.05 c_art=0.35 | Mechs: statuses=[bleed(4s)]; split=[0.2, 0.2, 0.2, 0.2, 0.2, 0.2]; triggers=[crit]
    - *Rule:* Throws 6 needles of a fifth of the hit each, and every needle rolls its own crit and lays Bleed. Each crit needle also lays a Metal debuff stack (+1.8 % Physical damage taken) for 8 s.
  - `flying-blade-retinue` (Flying Blade Retinue (Phi Nhận Trận), from `tech:hundred-blades-canon`) — `phys/metal` tags=[metal,sword,summon] cd=9s cost=0.06 c_art=0.6 | Mechs: empower(2); triggers=[art_fired,hit_landed]
    - *Rule:* Sends a flying sword that strikes every 2 s for 12 s; each firing adds another, with no cap on how many fly, and every blade hit lays a Metal debuff stack on the foe for 6 s. With 4 Metal stacks on the foe it breaks up to 12 of them, each 3 broken launching one more blade, and the firing hits 3 times as hard; the same blow lands without breaking if the foe is Sundered twice and you fired another art of this canon within 4 s or hold 8 Metal buff stacks.
  - `sundering-wedge` (Sundering Wedge (Liệt Thạch Tiết), from `tech:hundred-blades-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `phys/metal` tags=[metal,seal,curse,wedge] cd=5s cost=0.04 c_art=0.45 | Mechs: steps(2); statuses=[sundered(9s)]
    - *Rule:* A Physical hit that lays 2 Sundered (-150 resistance points a stack, up to 3) for 6 s. Fired into a foe already at 2 Sundered, or with another art of this canon fired that pulse, it cracks them open: 2.5 times the force and Exposed for 3 pulses. The firing after that, with the foe at 2 Sundered and either 6 Metal stacks on it or another canon art fired that pulse, breaks up to 12 stacks (each 3 broken a free 0.6 hit) for 4 times the force and Exposed again.
  - `metal-hundred-edge-flight` (Hundred-Edge Flight (Bách Nhận Phi Hành), from `item:metal-hundred-edge-flying-sword`) — `phys/metal` tags=[metal,sword,artifact,quick] cd=2s cost=0.03 c_art=0.9 | Mechs: empower(1); counters=[temper]; triggers=[hit_landed]
    - *Rule:* Counts as a Hundred-Blades Canon art. A quick Physical sword hit that lays a Metal debuff stack for 6 s. With 6 Metal stacks on the foe and either another canon art fired in the last 4 s or 4 Temper, it breaks up to 6 stacks (each 3 broken a free 0.5 hit) and hits 2.5 times as hard.
- **Equipped Wards:**
  - `metal-ironwall-drain` (Ironwall Drain (Thiết Bích Chân Khí), from `metal-ironwall-plate`) (payload=all:445, model=drain, drain=0.426)

### 4. Gear & Artifact Sets
- **Named `metal-hundred-edge-flying-sword`** — Hundred-Edge Flying Sword (Bách Nhận Phi Kiếm) (G3, base `phi_kiem`, el `kim`, fam `metal`) | Mods: attack_pct +18 [sword]; art_speed_pct +10 [sword]; crit_chance_pct +5 [physical]; stack_duration_pct +20 [kim, debuff]; crit_damage_pct +20 [physical]; stack_effect_pct +14 [kim, debuff]
- **Named `metal-ironwall-plate`** — Ironwall Plate (Thiết Bích Giáp) (G3, base `giap`, el `kim`, fam `metal`) | Mods: khi_huyet_pct +20; defense_pct +10; resist_pct +100 [physical]; block_rating +10; health_regen_inc_pct +20
- **Named `metal-ring-of-returning-edge`** — Ring of the Returning Edge (Phong Hồi Giới) (G3, base `nhan`, el `kim`, fam `metal`) | Mods: crit_chance_pct +8 [physical]; crit_damage_pct +40 [physical]; attack_pct +14 [physical]; art_speed_pct +8 [kim]; khi_huyet_pct +10
  - *Item Effect* **Edge Returns the Breath (Phong Hồi Khí)**: Each crit with a Physical hit restores 0.8 % of your maximum linh luc. Closes: your non-Physical hits cannot crit. | **Closes:** Your non-Physical hits cannot crit.
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `kim` · **Targets (7):** 4 keystones, 3 notables
  - **KEYSTONE `9000` Keen Edge (Lợi Phong)**: pierce_pct +25; crit_damage_pct +83.3 | Effect **Keen Edge (Lợi Phong)**: Your hits ignore the foe's block. Closes: your own block rating counts nothing. | **CLOSES (Downside):** your own block rating counts nothing
  - **KEYSTONE `4677` Ten Thousand Swords Return (Vạn Kiếm Quy Tông)**: attack_pct +37.5 [sword]; artifact_attack_pct +41.6 | Effect **Ten Thousand Swords Return (Vạn Kiếm Quy Tông)**: Your sword arts deal L5 +8 for each sword artifact you carry, cap +32. Closes: only arts with the sword tag may be slotted; your wards are 30 % weaker. | **CLOSES (Downside):** only arts with the sword form tag may be slotted; wards -30 %
  - **KEYSTONE `4678` Called Blow (Báo Chiêu)**: crit_damage_pct +83.3; art_speed_pct +41.6 | Effect **Called Blow (Báo Chiêu)**: Your crit chance is counted on a visible meter, not rolled (Effects Formulas A). Closes: crit chance cap 0.50 -> 0.35. | **CLOSES (Downside):** crit chance cap 0.50 -> 0.35
  - **KEYSTONE `9012` Hundred Refinements (Bách Luyện)**: artifact_power_pct +23; crit_damage_pct +66.6 | Effect **Hundred Refinements (Bách Luyện)**: Half your artifact power also counts as attack. Closes: art speed -20 %. | **CLOSES (Downside):** art speed −20 % (`art_speed_pct` −20)
  - `notable 723` **Metal Marrow (Kim Tủy)**: can_cot +1.33; attack_pct +6 [kim]
  - `notable 4141` **Serpent Spear (Xà Mâu)**: attack_pct +6 [kim]; accuracy_pct +8
  - `notable 3461` **Mountain Hollow (Sơn Cốc)**: khi_huyet_pct +6.6; resist_pct +125 [physical]
- **The Way:** canonical=`kiem` · facet=`Kiếm Tâm (Sword Heart) / Chính Trực (Straight Edge)` · unlocked=`kiem` · scripted=`none`
  - **Way `kiem` (Kiếm Đạo — Kiếm Tâm Thông Minh):** The Sword — a Sword Heart, Clear and Bright. Precision blades, flying swords, cold steel, edge body, and unmoving sword intent. (theme_stats: `accuracy_pct, art_cost_pct, art_speed_pct, artifact_attack_pct, attack_pct, block_rating, body_shield_pct, crit_chance_pct, crit_damage_pct, khi_huyet_pct, pierce_pct, soul_res_pct, tam_ma_resist_pct, than_thuc_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `55021.9` (Global Rank `#35`, Realm Pct `27.5%`, vs Realm Median `0.955x`) · combat_proven=`True` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`13` · mechanic_arts=`4` · roles=`companion_summon, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`counters, debuff, effects, empower, qi_restore, shield, steps, summon`
- **Synergy & Coherence:** focal=`metal` (4 layers) · enabler_layers=`4` · coherence=`84.6%` (`22` matched / `4` dead) · only_tag_stripped=`8` · mimic_rating=`trap`
- **Synergy Summary:** Metal · 4-layer synergy · 4 mechanic arts (8 roles) · 85% coherent · 28% realm Elo · 8 stripped by only_tag
- **Dead Scoped Mods:** `tech:heavenly-pivot-true-canon:stack_effect_pct['tho', 'debuff']; tech:heavenly-pivot-true-canon:stack_duration_pct['tho', 'debuff']; tech:drawn-out-edge-canon:art_speed_pct['slow']; tech:hundred-blades-canon:status_duration_pct['curse']`
- **Next Build Level Gaps (blocking BL8):** `lv8_mechanic_depth` (techniques): Deep active mechanics (mechanic_arts >=6, combat_roles >=4, distinct_mechanics >=5) [mech=4/6 (stripped=8), roles=8/4, dmech=8/5]

---

## #46 — Cố Dạ Lan (顧夜闌) [`co_da_lan`] · Group: `flagged_trap`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 2) · Age 560y · Sex `F` · Tier `A` · CL `8` / BL `7`
- **Name Gloss:** The night is far gone
- **Sect / Rank / Role:** Thính Vũ Lâu (ma/great; Tower Where One Listens to the Rain) | Rank: truong_lao | Role: War elder of Thính Vũ Lâu (age 560); came home at the Night Rain Edict in 906 and has never lost a duel
- **Wants:** One duel with Doãn Ngọc Hành, or with the wandering sword sage Tư Không Hạc Niên: the only two swords left she has not measured.
- **Secret:** In 951 she stood at the door of the guest master Văn Hải Khô's seclusion cell while the head drained him and took the Hollow Tide Scripture. The Tower was told he died of a deviation. She would keep the door again.
- **Authored Build Thesis (`build_note`):** Never lost a duel: a pure Metal root, swords only, one cut drawn out until it lands.
- **Traits:** `personality`: Wrathful: status_resist_pct +6; qi_deviation_pct +2.4; Brave: khi_huyet_pct +4; evade_pct -1.6; Loyal: mission_income_pct +3.4; escape_pct -2.4 | `calling`: Duelist: evade_pct +0.8; tam_ma_resist_pct -0.8 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat; Battle-hardened: status_resist_pct +3; healing_taken_pct -2.4; trigger: war_victory | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Robust (T2): Bone and body (căn cốt) gift. (can_cot +12; khi_huyet_pct +4) | `path`: Sword heart: Has become one with the sword; thinks in cuts. (attack_pct +6 [sword]; crit_chance_pct +3) | `lifestyle`: Duel-seeker: Travels to fight the strong; collects defeats as gladly as wins. (attack_pct +2)

### 2. Stats & Foundation
- **Archetype:** `kiem_tu` · **Root Elements:** kim:92 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:74, can_cot:80, than_hon:66, khi_van:58, dao_tam:76, mi_luc:50
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `thunder-in-the-rain-canon`** — Canon of the Thunder Heard in the Rain (Văn Lôi Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: attack_pct +12; linh_luc_pct +14; attack_pct +6 [kim]; attack_pct +6 [loi]; resist_pct +150 [lightning]; can_cot +1.33 | Unlocks: `answering-peal, chain-arc, sundering-wedge, bronze-answers, the-chain-carries-it-down, rain-before-the-peal`
- **AUX_1 `drawn-out-edge-canon`** — Drawn-Out Edge Canon (Trì Nhận Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: attack_pct +8; khi_huyet_pct +8; art_speed_pct +15 [slow]; crit_chance_pct +9 [sword]; crit_damage_pct +30 [sword]; stack_duration_pct +15 [sword] | Unlocks: `phantom-sword, coiling-thrust, flying-sword`
- **AUX_2 `hundred-blades-canon`** — Hundred-Blades Canon (Bách Nhận Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: linh_luc_pct +12; damage_more +3 [kim]; stack_duration_pct +10 [kim]; status_duration_pct +15 [curse]; crit_chance_pct +4 [kim]; art_speed_pct +7 [kim] | Unlocks: `needle-rain, flying-blade-retinue, sundering-wedge`
- **Unlocked Combat Arts (11 total):**
  - `answering-peal` (Answering Peal (Hồi Lôi), from `tech:thunder-in-the-rain-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `elem/thunder` tags=[lightning,peal,echo] cd=3s cost=0.03 c_art=0.9 | Mechs: empower(1); counters=[peal]; triggers=[crit,status_applied,crit]
    - *Rule:* Each crit, and each time the foe is newly Slowed, adds a Peal that lasts 8 s; at 3 Peals the next crit fires your last art again at 60 % and clears them. The Peal itself hits 3 times as hard with 3 Peals or three arts of its scripture fired in one pulse, and also 3 Thunder stacks on the foe or 2 on you.
  - `chain-arc` (Chain Arc (Liên Hoàn Lôi), from `tech:thunder-in-the-rain-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `elem/thunder` tags=[lightning,chain,quick] cd=3s cost=0.04 c_art=0.5 | Mechs: steps(2); split=[0.5, 0.5, 0.5, 0.5, 0.5]; triggers=[crit]
    - *Rule:* Strikes five times in a row, each hit rolling its own crit; every crit raises your crit chance by 6 for 3 s, stacking. With 4 Thunder stacks on you or the foe, or Overload Form up, it hits 1.6 times as hard, and the firing after that, with 2 Thunder stacks on you or 4 on the foe and also 3 Peals, 4 Charges or three arts of its scripture fired in one pulse, burns 2 of your Thunder stacks to strike 8 times at 2.5 times the strength.
  - `sundering-wedge` (Sundering Wedge (Liệt Thạch Tiết), from `tech:thunder-in-the-rain-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `phys/metal` tags=[metal,seal,curse,wedge] cd=5s cost=0.04 c_art=0.45 | Mechs: steps(2); statuses=[sundered(9s)]
    - *Rule:* A Physical hit that lays 2 Sundered (-150 resistance points a stack, up to 3) for 6 s. Fired into a foe already at 2 Sundered, or with another art of this canon fired that pulse, it cracks them open: 2.5 times the force and Exposed for 3 pulses. The firing after that, with the foe at 2 Sundered and either 6 Metal stacks on it or another canon art fired that pulse, breaks up to 12 stacks (each 3 broken a free 0.6 hit) for 4 times the force and Exposed again.
  - `bronze-answers` (Bronze Answers (Đồng Ứng), from `tech:thunder-in-the-rain-canon`) — `phys/metal` tags=[metal,sword,peal,echo] cd=3s cost=0.03 c_art=0.9 | Mechs: empower(1); counters=[peal]; triggers=[crit,hit_landed,crit]
    - *Rule:* Open only to a root that has not formed Thunder. A Metal cut. Each crit, and each counter-cut of Where the Drop Falls, adds a Peal that lasts 8 s; at 3 Peals your next Metal crit fires your last Metal art again at 60 % and clears them. The cut itself hits 3 times as hard with 3 Peals and either 4 Metal stacks on the foe or another art of the canon fired that pulse. The bronze rings, but no bolt comes.
  - `the-chain-carries-it-down` (The Chain Carries It Down (Liên Dẫn Lôi), from `tech:thunder-in-the-rain-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `elem/thunder` tags=[thunder,lightning,rain,chain] cd=4.5s cost=0.05 c_art=1.4 | Mechs: debuff=1stk/8.0s; counters=[chain_path]; triggers=[hit_landed,hit_landed,always]
    - *Rule:* Open only to a root that has formed Thunder. A Lightning strike (1 Thunder stack, 8 s). After any Metal art lands, the chain path stays open for 2 s: each Lightning art that hits a foe carrying a Metal stack chains a second Lightning bolt (c 0.5), dealing 8 % more damage for each Metal stack on the foe.
  - `rain-before-the-peal` (Rain Before the Peal (Lôi Tiền Vũ), from `tech:thunder-in-the-rain-canon`) — `phys/metal` tags=[metal,sword,thunder,rain,peal] cd=6s cost=0.05 c_art=1 | Mechs: debuff=3stk/8.0s; counters=[gathering_rain,rain_peal_wait]; triggers=[pulse,pulse,art_fired,art_fired,art_fired,pulse]
    - *Rule:* A Metal sword cut (3 Metal stacks, 8 s). Each half-second you stay Composed gives 1 Gathering Rain (2 per pulse); Pressing or casting any non-Metal art loses them all. Your next Metal art spends all Gathering Rain for 8 % more damage each; for a Thunder root, that cut (or this art) also lands a delayed Lightning bolt (c 1.8, 3 Thunder stacks) 2 s later.
  - `phantom-sword` (Phantom Sword (Huyễn Ảnh Kiếm), from `tech:drawn-out-edge-canon`) — `phys/-` tags=[sword,echo,afterimage] cd=3s cost=0.04 c_art=1.2 | Mechs: steps(2); counters=[afterimage]; triggers=[hit_landed,crit,crit]
    - *Rule:* Each of its hits and each crit of yours leaves an Afterimage; on a crit with 3 Afterimages, your last art fires again at 60 % and spends them. Fired with 4 Afterimages, Flurry Stance on, or 3 Bleed on the foe it hits 1.3 times as hard; the firing after that needs 7 Afterimages and either three canon arts in one pulse, you at 40 % health or less, or Flurry on; it spends 6 Afterimages and is three cuts of 2.8 times the force.
  - `coiling-thrust` (Coiling Thrust (Triền Thương Đột), from `tech:drawn-out-edge-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `phys/-` tags=[spear,reach,coil] cd=3s cost=0.04 c_art=1.3 | Mechs: steps(2); counters=[coil]; triggers=[art_fired]
    - *Rule:* Every spear or bow art of this canon you fire adds a Coil, with no cap. With 4 Coils, 3 Slowed Time on the foe, or two canon arts fired in one pulse the thrust spends 4 Coils and hits 2.2 times as hard; the thrust after that needs 6 Coils and either 4 Slowed Time or a Nocked Arrow loosed within 3 s; it spends 6 Coils and becomes five thrusts of 3.5 times the force that lay Exposed.
  - `flying-sword` (Flying Sword (Phi Kiếm), from `tech:drawn-out-edge-canon`) — `phys/-` tags=[sword,summon,heavy] cd=8s cost=0.06 c_art=1.5 | Mechs: empower(1); counters=[afterimage]; triggers=[art_fired,hit_landed]
    - *Rule:* Strikes once, then sends out a flying sword that hits every 1.5 s for 12 s; each firing adds another sword with no cap, and sword hits leave Afterimages. With 3 Afterimages and either three canon arts in one pulse, 4 Bleed on the foe, or 10 s since the last firing, the strike hits 2.8 times as hard and sends out 2 extra swords.
  - `needle-rain` (Needle Rain (Châm Vũ), from `tech:hundred-blades-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `phys/metal` tags=[metal,needle,split] cd=8s cost=0.05 c_art=0.35 | Mechs: statuses=[bleed(4s)]; split=[0.2, 0.2, 0.2, 0.2, 0.2, 0.2]; triggers=[crit]
    - *Rule:* Throws 6 needles of a fifth of the hit each, and every needle rolls its own crit and lays Bleed. Each crit needle also lays a Metal debuff stack (+1.8 % Physical damage taken) for 8 s.
  - `flying-blade-retinue` (Flying Blade Retinue (Phi Nhận Trận), from `tech:hundred-blades-canon`) — `phys/metal` tags=[metal,sword,summon] cd=9s cost=0.06 c_art=0.6 | Mechs: empower(2); triggers=[art_fired,hit_landed]
    - *Rule:* Sends a flying sword that strikes every 2 s for 12 s; each firing adds another, with no cap on how many fly, and every blade hit lays a Metal debuff stack on the foe for 6 s. With 4 Metal stacks on the foe it breaks up to 12 of them, each 3 broken launching one more blade, and the firing hits 3 times as hard; the same blow lands without breaking if the foe is Sundered twice and you fired another art of this canon within 4 s or hold 8 Metal buff stacks.
- **Equipped Reserve Arts:**
  - `blade-unbroken-edge-aura` (Unbroken Edge Aura (Bất Đoạn Nhận Quang), from `blade-unbroken-edge-ring`, reserve=0.15) grants=[crit_chance_pct +8 [sword]; art_speed_pct +12 [sword]] — *Rule:* While reserved, your sword arts crit 8 % more often and are 12 % faster.

### 4. Gear & Artifact Sets
- **Named `tvl-night-far-gone`** — Dạ Lan, the Sword of the Late Night (Dạ Lan Kiếm) (G4, base `phi_kiem`, el `kim`, fam `metal`) [unique, holder=co_da_lan(MATCH)] | Mods: attack_pct +22 [sword]; crit_chance_pct +6 [physical]; crit_damage_pct +30 [physical]; art_speed_pct +10 [sword]; pierce_pct +10
  - *Item Effect* **No Second Cut**: Dạ Lan, the Sword of the Late Night: Your first sword hit on the foe in a fight is a guaranteed crit and pierces their guard; your later hits on the foe deal a little less.
- **Named `blade-unbroken-edge-ring`** — Ring of Unbroken Edges (Bất Đoạn Nhận Giới) (G4, base `nhan`, el `-`, fam `blade`) [holder=A Nascent Soul sword cultivator who has not lost a duel in a century; otherwise Lost in the ruins of a sword sect(other)] | Mods: crit_chance_pct +8 [sword]; linh_luc_on_crit_pct +1.2; attack_pct +18 [sword]; art_speed_pct +14 [sword]; crit_damage_pct +50 [sword]; linh_luc_pct +8
  - *Item Effect* **Lingering Afterimage (Dư Ảnh Bất Tán)**: Your Blade counters (Afterimages, Coils) do not decay. Closes: your basic attack deals 30 % less. | **Closes:** Your basic attack deals 30 % less.
- **Named `tvl-kinh-dien-mail`** — Mail of Kinh Điện (Kinh Điện Giáp) (G4, base `giap`, el `kim`, fam `metal`) [unique, holder=co_da_lan(MATCH)] | Mods: defense_pct +10; khi_huyet_pct +14; resist_pct +150 [lightning]; evade_pct +6
- **Artifact Sets (Active & Partial):**
  - **The Undefeated (Bất Bại Song Kiện)** (`tvl-dalan-suite`, 2/2 — COMPLETE) | Equipped: `tvl-night-far-gone, tvl-kinh-dien-mail`
    - *Unlocked (2pc):* crit_damage_pct +15 [sword]; pierce_pct +5 | Effect **One Cut Drawn Out**: The Undefeated, full set: each second you go without attacking adds 12 % crit damage to your next sword art. The first sword art of each fight cannot be evaded. Return to the Scabbard (Quy Sao): after 3 s in which you fire no damaging art, the foe counts as unstruck again: No Second Cut and the first-art clause re-arm.
    - *Set Story:* Both come from Kinh Điện: the sword her father forged in 656 and the mail the Tower forged her in 1166 from the same mine. She wears them with the catalogue's Unbroken Edge ring, which keeps her drawn-out cut whole between strikes. Phượng Minh's right wing fan hangs in her room as a trophy and is not part of it.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `kim` · **Targets (6):** 3 keystones, 3 notables
  - **KEYSTONE `4677` Ten Thousand Swords Return (Vạn Kiếm Quy Tông)**: attack_pct +37.5 [sword]; artifact_attack_pct +41.6 | Effect **Ten Thousand Swords Return (Vạn Kiếm Quy Tông)**: Your sword arts deal L5 +8 for each sword artifact you carry, cap +32. Closes: only arts with the sword tag may be slotted; your wards are 30 % weaker. | **CLOSES (Downside):** only arts with the sword form tag may be slotted; wards -30 %
  - **KEYSTONE `9000` Keen Edge (Lợi Phong)**: pierce_pct +25; crit_damage_pct +83.3 | Effect **Keen Edge (Lợi Phong)**: Your hits ignore the foe's block. Closes: your own block rating counts nothing. | **CLOSES (Downside):** your own block rating counts nothing
  - **KEYSTONE `4678` Called Blow (Báo Chiêu)**: crit_damage_pct +83.3; art_speed_pct +41.6 | Effect **Called Blow (Báo Chiêu)**: Your crit chance is counted on a visible meter, not rolled (Effects Formulas A). Closes: crit chance cap 0.50 -> 0.35. | **CLOSES (Downside):** crit chance cap 0.50 -> 0.35
  - `notable 725` **Edge of Autumn (Thu Nhận)**: can_cot +1.33; attack_pct +6 [sword]
  - `notable 4270` **Sword Rainbow (Kiếm Hồng)**: crit_chance_pct +6 [sword]; attack_pct +6 [sword]
  - `notable 4280` **Sword Bow (Kiếm Cung)**: attack_pct +6 [sword]; crit_chance_pct +6 [sword]
- **The Way:** canonical=`kiem` · facet=`Kiếm Ý (Sword Intent)` · unlocked=`kiem` · scripted=`none`
  - **Way `kiem` (Kiếm Đạo — Kiếm Tâm Thông Minh):** The Sword — a Sword Heart, Clear and Bright. Precision blades, flying swords, cold steel, edge body, and unmoving sword intent. (theme_stats: `accuracy_pct, art_cost_pct, art_speed_pct, artifact_attack_pct, attack_pct, block_rating, body_shield_pct, crit_chance_pct, crit_damage_pct, khi_huyet_pct, pierce_pct, soul_res_pct, tam_ma_resist_pct, than_thuc_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `57093.1` (Global Rank `#30`, Realm Pct `40.0%`, vs Realm Median `0.991x`) · combat_proven=`True` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`12` · mechanic_arts=`5` · roles=`companion_summon, debuff_status, reserve_tempo, setup_combo, special_rule, strike` · distinct_mechanics=`counters, debuff, effects, empower, reserve, steps, summon`
- **Synergy & Coherence:** focal=`sword` (5 layers) · enabler_layers=`5` · coherence=`92.3%` (`24` matched / `2` dead) · only_tag_stripped=`6` · mimic_rating=`trap`
- **Synergy Summary:** Sword · 5-layer synergy · 5 mechanic arts (6 roles) · 92% coherent · 40% realm Elo · 6 stripped by only_tag
- **Dead Scoped Mods:** `tech:drawn-out-edge-canon:art_speed_pct['slow']; tech:hundred-blades-canon:status_duration_pct['curse']`
- **Next Build Level Gaps (blocking BL8):** `lv8_mechanic_depth` (techniques): Deep active mechanics (mechanic_arts >=6, combat_roles >=4, distinct_mechanics >=5) [mech=5/6 (stripped=6), roles=6/4, dmech=7/5]

---

## #47 — Ngũ Trấn Bắc (伍鎮北) [`ngu_tran_bac`] · Group: `flagged_trap`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 0) · Age 295y · Sex `M` · Tier `A` · CL `8` / BL `7`
- **Name Gloss:** Guard of the north; ngũ is a file of five soldiers
- **Sect / Rank / Role:** Thiên Xu Tông (trung/great; Sect of the Heavenly Pivot) | Rank: truong_lao | Role: Master of the Dao Quang Hall, the war-writ office: the Pivot's hawk
- **Wants:** A war against Thính Vũ Lâu now, while the Pivot can still win it, and the marshal's banner found so that the Pivot has a marshal again.
- **Secret:** He has traced Lôi Vô Danh's road after 803 from the soldiers' names scratched on the stones of Vi Thành Trại and the old ration rolls, and he is close to the abode on Thiên Tuyền Nguyên. He has told no one, not even Đỗ, because he means to be the one who raises the banner.
- **Authored Build Thesis (`build_note`):** A marshal without a banner: plants a war array, beats the drum, and drives the spear through the weakest file. His spear is plain and sits on the sword base (no spear base yet).
- **Traits:** `personality`: Warlike: status_resist_pct +6; cultivation_speed_pct -1; Ambitious: cultivation_speed_pct +1; tam_ma_resist_pct -1.6; Honest: tam_ma_resist_pct +1.6; stealth -1.6 | `calling`: Strategist: escape_pct +1.2; cultivation_speed_pct -0.5 | `gained`: Battle-hardened: status_resist_pct +3; healing_taken_pct -2.4; trigger: war_victory | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Robust (T2): Bone and body (căn cốt) gift. (can_cot +12; khi_huyet_pct +4) | `path`: Body-tempered: Has tempered flesh and bone as hard as the art; takes blows others die of. (khi_huyet_pct +6; defense_pct +4) | `lifestyle`: Hunter: Hunts spirit beasts for sport and parts. (attack_pct +2 [creature]; travel_speed_pct +2) | `coping`: Obsessive training: Copes by training until they bleed. (cultivation_speed_pct +3; qi_deviation_pct +3)

### 2. Stats & Foundation
- **Archetype:** `tran_su` · **Root Elements:** kim:84, tho:46, hoa:30 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:70, can_cot:82, than_hon:64, khi_van:58, dao_tam:72, mi_luc:62
- **Skills:** tran_phap:6

### 3. Techniques & Unlocked Combat Arts
- **MAIN `heavenly-pivot-true-canon`** — Heavenly Pivot True Canon (Thiên Xu Chân Kinh) (Tier 3, Layer 9/15) | Passives/Bonuses: defense_pct +12; than_thuc_pct +12; tam_ma_resist_pct +10; stack_effect_pct +16 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; attack_pct +8 [kim]; damage_more +3 [kim]; linh_luc_regen_inc_pct +16 | Unlocks: `the-pivot-does-not-turn, mountain-stance, weigh-the-heart, north-star-writ, stone-warden-call`
  - *Tech Effect* **The Pole Draws from the Vein (Xu Cực Dẫn Mạch)**: Heavenly Pivot True Canon, a passive art from layer 4 (authored wish d8): while you are Composed, you regain 0.2 % of your maximum linh lực each second for every 3 Earth stacks (Weights) on the foe, rounded down, with no cap.
- **AUX_1 `army-breaker-spear`** — Army-Breaker Spear (Phá Quân Thương Quyết) (Tier 2, Layer 12/12) | Passives/Bonuses: attack_pct +8; khi_huyet_pct +10; crit_damage_pct +30 [physical]; pierce_pct +6; block_rating +10; linh_luc_regen_inc_pct +8 | Unlocks: `the-seventh-star-falls, coiling-thrust, sundering-wedge`
- **AUX_2 `mountain-bone-body-art`** — Mountain Bone Body Art (Sơn Cốt Thể Thuật) (Tier 0, Layer 6/6) | Passives/Bonuses: block_rating +8; body_shield_pct +4; resist_pct +40 [physical]; attack_pct +1.5 [force] | Unlocks: `mountain-root-stance, bone-turning-palm`
- **Unlocked Combat Arts (10 total):**
  - `the-pivot-does-not-turn` (The Pivot Does Not Turn (Xu Bất Chuyển), from `tech:heavenly-pivot-true-canon`) — `elem/earth` tags=[earth,formation] cd=4s cost=0.03 c_art=0 | Mechs: counters=[pivot,pivot_half]; triggers=[art_fired,pulse,hit_landed,always,art_fired,art_fired,art_fired,art_fired,art_fired]
    - *Rule:* A still stance, held as a self-state (it takes no stance slot, so it lives beside Mountain Stance). Once raised it stays for the fight: while you are Composed, the foe gains 1 Earth stack (a Weight) for 10 s every 2 s, and each hit of your companions and summons lays 1 more (once a second: the flying edges orbiting the fixed point); your Metal arts deal 4 % more for each Earth stack on the foe, with no cap. Firing a movement art ends it, and the foe keeps only half of its Earth stacks (rounded down, laid again for 10 s). Each firing counts as a formation art.
  - `mountain-stance` (Mountain Stance (Trấn Sơn Thế), from `tech:heavenly-pivot-true-canon`) — `elem/earth` tags=[earth,stance,mountain] cd=4s cost=0.03 c_art=0 | Mechs: states=[mountain]; counters=[strata]; triggers=[art_fired,was_hit,was_hit]
    - *Rule:* Toggles a stance: you strike and cast slower and take less damage, and every hit you take adds an Earth stack for 12 s and a Stratum, and is answered by a free Physical hit of 0.6 (once every 3 s). Firing it again leaves the stance.
  - `weigh-the-heart` (Weigh the Heart (Quyền Tâm), from `tech:heavenly-pivot-true-canon`) — `phys/metal` tags=[metal,judgement,heavy] cd=6s cost=0.05 c_art=3 | Mechs: triggers=[always,always,always,always,always,always,always,always,always,always,hit_landed]
    - *Rule:* A judgement art: a Metal (Physical) hit that deals 3 % more for every element stack the foe carries (Fire, Water, Earth, Metal, Wood, Ice, Thunder, Wind and Light debuff stacks: every engine element pile, no cap), then strips 2 stacks from the foe's largest buff pile (the engine's reading of "its two longest buffs"). It cannot crit; the sect says a verdict should not be lucky.
  - `north-star-writ` (North Star Writ (Bắc Thần Hịch), from `tech:heavenly-pivot-true-canon`) — `phys/metal` tags=[metal,seal,writ] cd=8s cost=0.04 c_art=1.4 | Mechs: counters=[named]; triggers=[art_fired,always,pulse]
    - *Rule:* A writ under the Pole Star's seal (a seal art): a Metal strike that Names the foe for 8 s. While it is Named your companions and summons deal 30 % more to it, and each second it is above half its health it takes Withering for 2 s (a curse: it takes half healing).
  - `stone-warden-call` (Stone Warden Call (Thạch Vệ Triệu), from `tech:heavenly-pivot-true-canon`) — `elem/earth` tags=[earth,summon,cairn] cd=9s cost=0.08 c_art=0.8 | Mechs: steps(2); triggers=[art_fired,always,step_unlocked,step_unlocked]
    - *Rule:* Raises a stone warden for 14 s that strikes for 0.7 Physical every 3 s, 8 % faster per 3 Earth stacks you hold. Fired again with 6 Earth stacks it spends 6 for a second warden; then with 12 stacks and either 3 deep-vein arts in 10 s, under half health or a Slowed foe it spends 12 for two fast wardens and a 4 times slam.
  - `the-seventh-star-falls` (The Seventh Star Falls (Dao Quang Lạc), from `tech:army-breaker-spear`) — `phys/metal` tags=[spear,metal,heavy,called] cd=6s cost=0.05 c_art=1.6 | Mechs: counters=[momentum]; triggers=[pulse,hit_landed,pulse,always,art_fired,art_fired,hit_landed]
    - *Rule:* The Army-Breaker's waited thrust, and the spear's Momentum (with the authored wish d21, The Army Fights, the Marshal Waits). Each full second in which you fire no damaging or movement art and evade nothing (the Composed clock: an evade is an act) adds 1 Momentum, and each second one of your companions' or summons' hits lands while you wait adds 1 more (their hits are not yours, so they keep your wait). Momentum loses a twentieth of itself each second; each second of waiting past the fifth costs 1 % of your linh lực. This thrust deals 5 % more for each Momentum, ignores the foe's block and passes half of its ward shields (bypass 0.5, the engine's cap), then spends all the Momentum. With full Momentum (10 or more) it also breaks the foe's guard open: Exposed for 3 s (the engine's reading of "breaks one formation link or summoned ward"). The basic attack does not break the wait (the Composed clock's rule).
  - `coiling-thrust` (Coiling Thrust (Triền Thương Đột), from `tech:army-breaker-spear`) — `phys/-` tags=[spear,reach,coil] cd=3s cost=0.04 c_art=1.3 | Mechs: steps(2); counters=[coil]; triggers=[art_fired]
    - *Rule:* Every spear or bow art of this canon you fire adds a Coil, with no cap. With 4 Coils, 3 Slowed Time on the foe, or two canon arts fired in one pulse the thrust spends 4 Coils and hits 2.2 times as hard; the thrust after that needs 6 Coils and either 4 Slowed Time or a Nocked Arrow loosed within 3 s; it spends 6 Coils and becomes five thrusts of 3.5 times the force that lay Exposed.
  - `sundering-wedge` (Sundering Wedge (Liệt Thạch Tiết), from `tech:army-breaker-spear`) — `phys/metal` tags=[metal,seal,curse,wedge] cd=5s cost=0.04 c_art=0.45 | Mechs: steps(2); statuses=[sundered(9s)]
    - *Rule:* A Physical hit that lays 2 Sundered (-150 resistance points a stack, up to 3) for 6 s. Fired into a foe already at 2 Sundered, or with another art of this canon fired that pulse, it cracks them open: 2.5 times the force and Exposed for 3 pulses. The firing after that, with the foe at 2 Sundered and either 6 Metal stacks on it or another canon art fired that pulse, breaks up to 12 stacks (each 3 broken a free 0.6 hit) for 4 times the force and Exposed again.
  - `mountain-root-stance` (Mountain Root Stance (Sơn Căn Thế), from `tech:mountain-bone-body-art`) — `phys/-` tags=[body,stance,buff] cd=6s cost=0.03 c_art=1 | Mechs: states=[mountain-root]; triggers=[art_fired,was_hit,always]
    - *Rule:* Toggles Mountain Root: 20 % less damage taken, +15 block and a little health regeneration, but your arts are 20 % slower and Rolling Barrage Fist is suppressed. In the form every hit you take strikes back (twice a pulse at most), and each 5 % of health held as body shield adds 4 resistance.
  - `bone-turning-palm` (Bone-Turning Palm (Chuyển Cốt Chưởng), from `tech:mountain-bone-body-art`) — `phys/-` tags=[palm,heavy,body] cd=4s cost=0.05 c_art=2.3 | Mechs: statuses=[qi_disruption(s)]; convert=force(50%)
    - *Rule:* A heavy palm whose force passes through the body: half of the blow lands as Force and meets the foe's Force defence instead of its Physical one, and it leaves a Qi Disruption. It counts as a palm art for any echo.

### 4. Gear & Artifact Sets
- **Named `tx-seventh-star-drum`** — War Drum of the Seventh Star (Dao Quang Chiến Cổ) (G3, base `co`, el `kim`, fam `metal`) [unique, holder=ngu_tran_bac(MATCH)] | Mods: attack_pct +15 [companion]; art_speed_pct +10 [artifact]; khi_huyet_pct +10; stack_grant +1 [kim, debuff]
  - *Item Effect* **Beat to Quarters**: War Drum of the Seventh Star: when you fire a summon or formation art (one tagged summon or formation), the drum musters your side: one free Physical hit of 0.5 at once (the engine's reading of "every companion and summon you command strikes once"). Once each 10 s.
- **Named `tx-dao-quang-war-flag`** — War Flag of the Dao Quang Hall (Dao Quang Chiến Kỳ) (G4, base `ky`, el `kim`, fam `metal`) [unique, holder=ngu_tran_bac(MATCH)] | Mods: attack_pct +18 [companion]; stack_effect_pct +24 [tho, buff]; than_thuc_pct +5; khi_huyet_pct +10; companion_power_pct +10; companion_speed_pct +10
- **Named `tx-marshal-spear`** — Spear of the Seventh File (Đệ Thất Hàng Thương) (G3, base `phi_kiem`, el `kim`, fam `metal`) [unique, holder=ngu_tran_bac(MATCH)] | Mods: attack_pct +16 [physical]; pierce_pct +10; crit_chance_pct +6 [physical]; art_speed_pct +8 [kim]
- **Artifact Sets (Active & Partial):**
  - **Drum, Flag and Spear (Cổ Kỳ Thương)** (`tx-dao-quang-kit`, 3/3 — COMPLETE) | Equipped: `tx-seventh-star-drum, tx-dao-quang-war-flag, tx-marshal-spear`
    - *Unlocked (2pc):* attack_pct +10 [companion]; pierce_pct +5
    - *Unlocked (3pc):* none | Effect **The Weakest File (Nhược Hàng)**: Drum, Flag and Spear, full set: each time the drum strikes (Beat to Quarters fires), the foe is marked as the weak file for 6 s; while it is marked, your spear arts and your companions' and summons' strikes pierce its resistances (40 resistance points ignored, about a fifth of a same-realm foe's). "The foe with the least health" and "when it dies the drum strikes again" fall away in a one-against-one fight.
    - *Set Story:* The Dao Quang Hall's war kit, made piece by piece for its masters over four centuries. Ngũ Trấn Bắc holds all three, and wants the Armoured Horse to go with them.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `kim` · **Targets (9):** 1 keystones, 8 notables
  - **KEYSTONE `3839` Earth Vein Tap (Địa Mạch Dẫn)**: formation_power_pct +25; linh_luc_regen_inc_pct +31.2 | Effect **Earth Vein Tap (Địa Mạch Dẫn)**: While your own formation stands, linh lực regeneration +50 % increased; with none, none. Closes: no linh lực regeneration while no formation of yours stands. | **CLOSES (Downside):** no linh lực regeneration while no formation of yours stands
  - `notable 723` **Metal Marrow (Kim Tủy)**: can_cot +1.33; attack_pct +6 [kim]
  - `notable 4141` **Serpent Spear (Xà Mâu)**: attack_pct +6 [kim]; accuracy_pct +8
  - `notable 3461` **Mountain Hollow (Sơn Cốc)**: khi_huyet_pct +6.6; resist_pct +125 [physical]
  - `notable 3236` **Array Gate (Trận Môn)**: attack_pct +6 [formation]; art_speed_pct +10 [formation]
  - `notable 3134` **Eye of the Array (Trận Nhãn)**: attack_pct +7.5 [formation]; accuracy_pct +6
  - `notable 4384` **Spear Thrust (Thứ Thương)**: attack_pct +5 [physical]; accuracy_pct +8
  - `notable 4379` **Long Spear (Trường Thương)**: attack_pct +5 [physical]; resist_pen_pct +50 [physical]
  - `notable 4058` **Piercing Arrowhead (Xuyên Kim Tiễn)**: resist_pen_pct +62 [physical]; pierce_pct +3
- **The Way:** canonical=`tran_seal` · facet=`Trấn Thiên (Suppressing Heaven) / Khóa Khí` · unlocked=`tran_seal` · scripted=`none`
  - **Way `tran_seal` (Trấn Đạo — Trấn Thiên):** Sealing — Suppressing Heaven. Lockout-free Silence chains, qi-spending suppression, beast binding, inescapable prisons, and coiled Self-Seal release. (theme_stats: `attack_pct, defense_pct, formation_power_pct, khi_huyet_pct, resist_pen_pct, status_duration_pct, status_resist_pct, than_thuc_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `52658.8` (Global Rank `#40`, Realm Pct `15.0%`, vs Realm Median `0.914x`) · combat_proven=`False` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`10` · mechanic_arts=`10` · roles=`companion_summon, counter_state, debuff_status, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, convert, counters, debuff, effects, qi_restore, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`physical` (5 layers) · enabler_layers=`5` · coherence=`95.8%` (`23` matched / `1` dead) · only_tag_stripped=`0` · mimic_rating=`trap`
- **Synergy Summary:** Physical · 5-layer synergy · 10 mechanic arts (7 roles) · 96% coherent · 15% realm Elo
- **Dead Scoped Mods:** `item:tx-seventh-star-drum:art_speed_pct['artifact']`
- **Next Build Level Gaps (blocking BL8):** `lv8_combat_proven` (tactics): Combat-proven Elo (realm_elo_pct >=50% OR elo_vs_median >=0.95 OR global_rank <=5) [realm_pct=15%, vs_med=0.914x, global=#40]

---

## #48 — Trầm Tịch Dương (沈夕陽) [`tram_tich_duong`] · Group: `flagged_trap`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 2) · Age 550y · Sex `M` · Tier `A` · CL `7` / BL `6`
- **Name Gloss:** The setting sun
- **Sect / Rank / Role:** Lạc Hà Tông (trung/great; Sect of the Drifting Sunset Clouds) | Rank: truong_lao | Role: First elder of Lạc Hà Tông and keeper of the treasury; its second head (940-1160)
- **Wants:** To see the Lone Duck Ring back in the treasury vault, where the founder left it, before he dies; and never to pay for another war.
- **Secret:** For twenty years he has been buying up Lạc Hà's debt to Thiên Bảo Trai a note at a time, through Kim Vạn Lý, out of a private hoard he began in 803. The sect calls it greed. He now holds a third of the loan, so a third of the interest the head pays goes to him, and she does not know her creditor is her own master. He means to tear the notes up on the day the ring comes home.
- **Authored Build Thesis (`build_note`):** A wall that keeps a tally: he lets the foe spend, then calls the debt with the Ruin Ledger and the Vô Định Tally.
- **Traits:** `personality`: Stubborn: status_resist_pct +6; escape_pct -2.4; Greedy: mission_income_pct +3.4; tam_ma_resist_pct -1.6; Cautious: evade_pct +1.6; khi_huyet_pct -4 | `calling`: Merchant: travel_speed_pct +4; tam_ma_resist_pct -0.8 | `gained`: Grieving: cultivation_speed_pct -3.6; trigger: bereaved | `upbringing`: Merchant's child: Raised behind a counter; counts in their sleep. (mission_income_pct +8) | `talent`: Dao-hearted (T3): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +20; tam_ma_resist_pct +12) | `path`: Flawless foundation: Built every stage without a crack; slow and sure. (breakthrough_chance +3; linh_luc_pct +4) | `lifestyle`: Chronicler: Keeps records of the world's affairs; knows every lineage. (than_thuc_pct +2) | `coping`: Hoarding: Copes by gathering stones and pills against a disaster that may come. (mission_income_pct +3)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** tho:86, moc:56 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:72, can_cot:78, than_hon:66, khi_van:62, dao_tam:80, mi_luc:58
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `sunset-cloud-canon`** — Drifting Sunset Cloud True Canon (Lạc Hà Chân Kinh) (Tier 3, Layer 14/15) | Passives/Bonuses: khi_huyet_pct +12; defense_pct +12; tam_ma_resist_pct +10; khi_huyet_pct +6.6; health_regen_inc_pct +13.3; dao_tam +1.33; breakthrough_chance +0.8; stack_effect_pct +14 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; attack_pct +8 [tho]; linh_luc_regen_inc_pct +14 | Unlocks: `the-sunset-clouds-fly-with-the-lone-duck, sinking-weight, second-spring, last-light-on-the-field`
  - *Tech Effect* **The Glow Deepens (Hà Thâm)**: Drifting Sunset Cloud True Canon (passive art, layer 3, authored wish d3): your glow clock is the fight's time plus 1.5 s per damaging blow taken this fight (approximating 1 s per 2 % max health lost to blows; healing never lowers it). For every 6 s on your glow clock, your Earth arts deal 4 % more damage, with no cap.
- **AUX_1 `ruin-ledger-scripture`** — Ruin Ledger Scripture (Phế Trướng Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: tam_ma_resist_pct +10; art_speed_pct +12 [curse]; status_duration_pct +20 [curse]; attack_pct +6 [chaos]; art_cost_pct -2 [curse] | Unlocks: `fraying-thread, ripening-curse, gathered-ruin-verdict`
  - *Tech Effect* **Written in the Ledger**: Ruin Ledger Scripture (passive art, layer 3, authored wish d12): every damaging hit you take (at most 1 per pulse) marks a Debt counter for 10 s; firing Gathered Ruin Verdict spends those Debt counters to deal +15 % more damage per Debt.
- **Unlocked Combat Arts (7 total):**
  - `the-sunset-clouds-fly-with-the-lone-duck` (The Sunset Clouds Fly with the Lone Duck (Lạc Hà Cô Vụ Tề Phi), from `tech:sunset-cloud-canon`) — `elem/earth` tags=[earth,formation] cd=4s cost=0.05 c_art=0 | Mechs: states=[sunset-cloud]; counters=[sunset_cloud,glow_clock]; guards(1); triggers=[art_fired,art_fired,pulse,pulse,pulse,pulse,pulse,was_hit]
    - *Rule:* Raises a glowing cloud (a Field) for 10 s (enters the Sunset Cloud Field stance if you hold no other stance, so it never overwrites Mountain Stance). Each second while the cloud stands, the foe gains 1 Earth stack (10 s) and you heal 1 % of your health; at 5 or more Earth stacks on the foe, it also takes 1 Slowed Time (2 s). Also keeps your glow clock: +1 s each second of the fight plus +1.5 s per damaging blow taken (never wound back by healing).
  - `sinking-weight` (Sinking Weight (Trầm Trọng Ấn), from `tech:sunset-cloud-canon`) — `elem/earth` tags=[earth,seal,weight] cd=6s cost=0.06 c_art=2.6 | Mechs: debuff=3stk/6s; steps(2); triggers=[step_unlocked]
    - *Rule:* An Earth seal that lays 3 Earth stacks on the foe. Fired again it spends 6 of them for a heavier hit and 2 Slowed Time (or opens on 4 Strata), then spends 9 for a 3.5 times hit, 3 more Slowed Time and a 2 s delay on every foe art (or opens in Mountain Stance, or on a foe already Slowed 4 deep).
  - `second-spring` (Second Spring (Tái Xuân), from `tech:sunset-cloud-canon`) — `elem/wood` tags=[wood,heal,spring] cd=8s cost=0.05 c_art=0 c_heal=2.5 | Mechs: steps(2); counters=[spring,seed]; guards(1); triggers=[heal_restored,heal_restored]
    - *Rule:* Heals you when you are at 95 % health or less. Every heal from a healing art counts a Spring, and at 3 Springs your last art fires again at 40 % (once more per further 3), resetting the count. Fired with 6 Wood stacks, 2 Seeds or in Rooted Form it heals more and strikes; the firing after that, with 3 Springs or you at 40 % health or less, heals hugely, strikes for a great hit and fires your last art again in full.
  - `last-light-on-the-field` (Last Light on the Field (Tàn Chiếu Điền), from `tech:sunset-cloud-canon`) — `phys/earth` tags=[earth,heavy] cd=7s cost=0.06 c_art=1.8 | Mechs: counters=[glow_clock]; guards(1); triggers=[art_fired]
    - *Rule:* Calls the cloud down on the foe. Cannot fire until 10 s on your glow clock (or fight time), unless the foe carries 10 or more Earth stacks. Consumes all Earth debuff stacks on the foe and deals 12 % more Earth damage per stack consumed, with no cap.
  - `fraying-thread` (Fraying Thread (Tơ Rã), from `tech:ruin-ledger-scripture`) — `elem/-` tags=[chaos,thread,curse] cd=3s cost=0.04 c_art=0.25 | Mechs: empower(3); statuses=[sundered(2s)]; counters=[fray]; triggers=[status_applied]
    - *Rule:* A chaos thread that lays Sundered. Every status or stack batch you land adds a Fray for 12 s, with no cap. With 6 Fray it spends them and tears the foe for 3 times the force; a foe wearing 3 different statuses takes 1.8 times, and 3 Fray spent when you fired another art of this scripture the same pulse tear for 3.5 times.
  - `ripening-curse` (Ripening Curse (Thục Chú), from `tech:ruin-ledger-scripture`) — `elem/-` tags=[chaos,seal,curse] cd=4s cost=0.05 c_art=0.4 | Mechs: steps(2); statuses=[stagnation(2s)]; counters=[fray]; triggers=[art_fired]
    - *Rule:* A chaos hit that lays Stagnation and hits 3 % harder (damage more) for every different status already on the foe. Fired in a row, it ripens: a Budding Curse (1.4 times, 2 more Stagnation) when the foe has 2 Stagnation or you fired Fraying Thread within 4 s, then a Blooming Curse (3 times, 3 more Stagnation) at 5 Stagnation, 4 different statuses or 5 Fray.
  - `gathered-ruin-verdict` (Gathered Ruin Verdict (Tụ Phế Phán), from `tech:ruin-ledger-scripture`) — `elem/-` tags=[chaos,verdict,curse] cd=6s cost=0.04 c_art=0.45 | Mechs: empower(3); statuses=[exposed(2s)]; counters=[fray]; triggers=[status_applied]
    - *Rule:* Each status or stack batch you land banks 3 % damage more for your next art, up to 5 times, and the next art spends it; the Verdict itself lays Exposed. It becomes a Final Verdict of 4 times the force when it spends 4 Fray, 3.5 times when the foe wears 4 different statuses or you cast Ripening Curse within 4 s.

### 4. Gear & Artifact Sets
- **Named `lh-vo-dinh-tally`** — Vô Định Tally (Vô Định Trù) (G4, base `ngoc_boi`, el `tho`, fam `earth`) [unique, holder=tram_tich_duong(MATCH)] | Mods: khi_huyet_pct +14; defense_pct +8; leech_health_pct +20; stack_effect_pct +24 [tho, buff]
  - *Item Effect* **Every Debt Written**: Vô Định Tally: each damaging blow you take adds 1 mark to your tally. Once per fight, when the tally reaches 8 marks or you fall to half health (with at least 1 mark), you call the tally: the foe takes a Physical Earth-ledger strike of c 0.35 per tallied mark (outside the trigger budget), and the tally resets.
- **Named `lh-fathers-copper`** — Father's Copper (Phụ Đồng Tiền) (G4, base `tien_tieu`, el `tho`, fam `earth`) [unique, holder=tram_tich_duong(MATCH)] | Mods: block_rating +15; defense_pct +8; khi_huyet_pct +12; stack_effect_pct +20 [tho, buff]
- **Named `lh-treasury-wall-armour`** — Treasury Wall Armour (Khố Bích Giáp) (G4, base `giap`, el `tho`, fam `earth`) [unique, holder=tram_tich_duong(MATCH)] | Mods: khi_huyet_pct +14; body_shield_pct +30; defense_pct +8; resist_pct +150 [physical]
- **Artifact Sets (Active & Partial):**
  - **Debt and Wall (Trái Bích Tam Bảo)** (`lh-debt-and-wall`, 3/3 — COMPLETE) | Equipped: `lh-vo-dinh-tally, lh-fathers-copper, lh-treasury-wall-armour`
    - *Unlocked (2pc):* block_rating +8; khi_huyet_pct +6
    - *Unlocked (3pc):* none | Effect **Every Debt Called (Hữu Trái Tất Hoàn)**: Debt and Wall, full set (3 pieces): the Vô Định Tally also adds 1 mark each time you block damage (once per hit, never double-counted with damage taken), may be called a second time each fight (at 8 more marks or <= 40 % HP), and each call grants a body shield of 2 % of your maximum health per tallied mark.
    - *Set Story:* His wife's tally, his father's copper and the old treasury's door: what Trầm Tịch Dương has counted on for five centuries. All three are his. The Mirror of the Second Seat stays in the treasury hall, unworn while he wears the wall.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `tho` · **Targets (8):** 3 keystones, 5 notables
  - **KEYSTONE `3838` Immovable Mountain (Bất Động Sơn)**: attack_pct +22.5 [slow]; khi_huyet_pct +25; block_rating +25; resist_pct +312 [physical] | Effect **Immovable Mountain (Bất Động Sơn)**: Slowed Time and timer delays never land on you. Closes: art speed modifiers do nothing for you. | **CLOSES (Downside):** art speed modifiers do nothing
  - **KEYSTONE `8999` Layered Earth (Hậu Thổ Tích)**: block_rating +75; defense_pct +20 | Effect **Layered Earth (Hậu Thổ Tích)**: Each hit you block raises your defence by 3 % until the fight ends, cap +30. Closes: your evade counts nothing. | **CLOSES (Downside):** your evade counts nothing
  - **KEYSTONE `9010` Earthen Armour (Thổ Giáp)**: body_shield_pct +58.8; defense_pct +20 | Effect **Earthen Armour (Thổ Giáp)**: After 3 s without being hit, your body shield refills 10 % a pulse. Closes: maximum linh lực -20 %. | **CLOSES (Downside):** maximum linh lực −20 % (`linh_luc_pct` −20)
  - `notable 707` **Solid Ground (Kiên Địa)**: dao_tam +1.33; khi_huyet_pct +6.6
  - `notable 3432` **Gate of Faith (Tín Môn)**: breakthrough_chance +0.8; dao_tam +1.33
  - `notable 3449` **Blessed Basin (Phúc Địa)**: khi_huyet_pct +6.6; health_regen_inc_pct +13.3
  - `notable 3724` **Earthen Gate (Thổ Môn)**: block_rating +10; khi_huyet_pct +6.6
  - `notable 3177` **Ore Seam (Khoáng Tầng)**: refining_success +2; co_duyen_pct +13.3
- **The Way:** canonical=`nhan_qua` · facet=`Nợ (Debts: Owed and Called)` · unlocked=`nhan_qua` · scripted=`none`
  - **Way `nhan_qua` (Nhân Quả Đạo — Gieo Nhân Gặt Quả):** Karma — Sow the Cause, Reap the Fruit. Delayed Karma Chaos payouts, front-loaded Borrowed Power loans, Retribution vengeance, fated causes, and Sever cleanses. (theme_stats: `attack_pct, block_rating, co_duyen_pct, companion_power_pct, crit_damage_pct, healing_pct, khi_huyet_pct, soul_res_pct, status_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `63871.0` (Global Rank `#13`, Realm Pct `80.0%`, vs Realm Median `1.109x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`7` · mechanic_arts=`7` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`counters, debuff, effects, empower, guards, heal, shield, states, statuses, steps`
- **Synergy & Coherence:** focal=`earth` (5 layers) · enabler_layers=`5` · coherence=`70.0%` (`7` matched / `3` dead) · only_tag_stripped=`0` · mimic_rating=`partial`
- **Synergy Summary:** Earth · 5-layer synergy · 7 mechanic arts (8 roles) · 70% coherent · 80% realm Elo
- **Dead Scoped Mods:** `tree:3838:attack_pct['slow']; item:lh-vo-dinh-tally:stack_effect_pct['tho', 'buff']; item:lh-fathers-copper:stack_effect_pct['tho', 'buff']`
- **Next Build Level Gaps (blocking BL7):** `lv7_synergy_coherence` (gear): Clean cross-layer tag coherence (synergy_coherence >=0.75) [coherence=70% (7/10, dead=3)]

---

## #49 — Lăng Hồng Tiêu (凌紅霄) [`lang_hong_tieu`] · Group: `flagged_trap`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 0) · Age 310y · Sex `F` · Tier `A` · HEROINE · CL `7` / BL `5`
- **Name Gloss:** Soaring Crimson Vault — wild sunset sword sweeping above three regions
- **Sect / Rank / Role:** Unaffiliated / Rogue | Rank: - | Role: Legendary Wandering Crimson-Cloud Sword Beauty; feared by sect bullies across three regions yet quietly fond of roadside plum wine and honest rookies
- **Wants:** To drink through every famous mountain spring under heaven without bowing to any patriarch's seal — and to leave bullies three regions wide thinking twice before taxing a helpless rookie.
- **Secret:** Three centuries ago she walked away from a dying minor lineage's bloodline feud after refusing to execute captive apprentices; she still visits lonely roadside shrines each autumn to pour out three bowls of plum wine for fellow orphans who never survived to reach Foundation Establishment.
- **Authored Build Thesis (`build_note`):** Blurs through duels in gale-borne crimson afterimages, slicing proud sect arrays open before laughing over a freshly uncorked plum-wine gourd.
- **Traits:** `personality`: Brave: khi_huyet_pct +4; evade_pct -1.6; Generous: mi_luc +2.4; mission_income_pct -3.4; Fickle: escape_pct +2.4; status_resist_pct -6 | `calling`: Wanderer: travel_speed_pct +4; mission_income_pct -1.7 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Street orphan: Survived alone in a city's gutters; trusts no one, misses nothing. (escape_pct +4; stealth +3) | `talent`: Peerless (T3): Charm (mị lực) gift. (mi_luc +20); Brilliant (T2): Comprehension (ngộ tính) gift. (ngo_tinh +12; cultivation_speed_pct +3) | `path`: Sword heart: Has become one with the sword; thinks in cuts. (attack_pct +6 [sword]; crit_chance_pct +3) | `lifestyle`: Drinker: Loves spirit wine more than is wise. (mi_luc +2; cultivation_speed_pct -2)

### 2. Stats & Foundation
- **Archetype:** `kiem_tu` · **Root Elements:** hoa:84 · **Variant Roots:** phong:78
- **Thiên Phú (6 stats):** ngo_tinh:84, can_cot:76, than_hon:80, khi_van:82, dao_tam:82, mi_luc:92
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `thien_hoa`** — Xích Diễm Thiên Kinh (Tier 3, Layer 13/15) | Passives/Bonuses: linh_luc_pct +18; defense_pct +10; tam_ma_resist_pct +10 | Unlocks: `-`
- **AUX_1 `afterimage-sword-canon`** — Afterimage Sword Canon (Tàn Ảnh Kiếm Kinh) (Tier 2, Layer 11/12) | Passives/Bonuses: attack_pct +10; khi_huyet_pct +10; crit_chance_pct +9 [sword]; crit_damage_pct +30 [sword]; art_speed_pct +10; status_duration_pct +15 | Unlocks: `flurry-stance, phantom-sword, triple-draw, flying-sword`
- **AUX_2 `contract-sword-canon`** — Contract Sword Canon (Khế Kiếm Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: attack_pct +10; attack_pct +6 [sword]; crit_chance_pct +5 [sword]; evade_pct +4; linh_luc_regen_inc_pct +3 | Unlocks: `final-count, step-back`
  - *Tech Effect* **Serve a Term**: Contract Sword Canon (layer 1): each pulse you are Pressing (or evade an attack, at most 1 per pulse) and landed no art hit serves 1 Term (Khoản); each enemy art hit you take strikes 1 Term off.
- **Unlocked Combat Arts (8 total):**
  - `flurry-stance` (Flurry Stance (Loạn Đao Thế), from `tech:afterimage-sword-canon`) — `phys/-` tags=[saber,stance] cd=4s cost=0.03 c_art=1.2 | Mechs: states=[flurry]; triggers=[art_fired]
    - *Rule:* Firing it enters Flurry, firing it again leaves it. In Flurry your basic attack is 25 % faster, hits a tenth harder and returns linh lực, but your plain sword and broad saber arts are suppressed.
  - `phantom-sword` (Phantom Sword (Huyễn Ảnh Kiếm), from `tech:afterimage-sword-canon`) — `phys/-` tags=[sword,echo,afterimage] cd=3s cost=0.04 c_art=1.2 | Mechs: steps(2); counters=[afterimage]; triggers=[hit_landed,crit,crit]
    - *Rule:* Each of its hits and each crit of yours leaves an Afterimage; on a crit with 3 Afterimages, your last art fires again at 60 % and spends them. Fired with 4 Afterimages, Flurry Stance on, or 3 Bleed on the foe it hits 1.3 times as hard; the firing after that needs 7 Afterimages and either three canon arts in one pulse, you at 40 % health or less, or Flurry on; it spends 6 Afterimages and is three cuts of 2.8 times the force.
  - `triple-draw` (Triple Draw (Tam Bạt Đao), from `tech:afterimage-sword-canon`) — `phys/-` tags=[saber,heavy,burst] cd=6s cost=0.03 c_art=1.4 | Mechs: empower(1); statuses=[bleed(s)]; counters=[draw]; charges=3; triggers=[art_fired,hit_landed]
    - *Rule:* Holds 3 charges; a spent charge returns after the minimum cooldown and all return after 6 s. Each draw in the last 4 s adds a 0.15-coefficient cut to the hit, and a draw with 2 draws in 4 s and either 2 Bleed on the foe, three canon arts in one pulse, or you at 40 % health or less hits 1.9 times as hard.
  - `flying-sword` (Flying Sword (Phi Kiếm), from `tech:afterimage-sword-canon`) — `phys/-` tags=[sword,summon,heavy] cd=8s cost=0.06 c_art=1.5 | Mechs: empower(1); counters=[afterimage]; triggers=[art_fired,hit_landed]
    - *Rule:* Strikes once, then sends out a flying sword that hits every 1.5 s for 12 s; each firing adds another sword with no cap, and sword hits leave Afterimages. With 3 Afterimages and either three canon arts in one pulse, 4 Bleed on the foe, or 10 s since the last firing, the strike hits 2.8 times as hard and sends out 2 extra swords.
  - `final-count` (Final Count (Tận Số), from `tech:contract-sword-canon`) — `elem/metal` tags=[kim,sword,heavy] cd=7s cost=0.05 c_art=2.2 | Mechs: debuff=2stk/6s; empower(1); counters=[term,term_struck]; triggers=[always,always,hit_landed,was_evaded]
    - *Rule:* A finishing Metal strike that lays 2 Metal debuff stacks for 6 s and spends all served Terms: each Term adds 18 % damage and 6 % crit chance to the strike. At 5 or more Terms, the strike hits 1.6 times as hard, bypasses 40 % of ward shields and penetrates 80 points of defence.
  - `step-back` (Step Back (Thoái Bộ), from `tech:contract-sword-canon`) — `elem/metal` tags=[kim,sword,movement] cd=1.55s cost=0.02 c_art=0 | Mechs: triggers=[art_fired,broken,hit_landed]
    - *Rule:* A quick movement step back: puts you in Pressing and grants 18 evade for 1.5 s. After your hit makes the foe Broken or drains the foe's main ward (linh lực at or below 5 %, once per fight), you gain 35 evade for 1 s.
  - `flying-sword-strike` (Flying Sword Strike (Phi Kiếm Trảm), from `base_weapon:phi_kiem`) *(base-weapon rolled)* — `phys/-` tags=[sword,artifact,quick] cd=2s cost=0.03 c_art=1.97 | Mechs: straight strike/effect
    - *Rule:* The sword leaves the hand and cuts: a plain quick Physical hit.
  - `gourd-spout` (Gourd Spout (Hồ Lô Phún), from `base_weapon:ho_lo`) *(base-weapon rolled)* — `phys/-` tags=[artifact] cd=3s cost=0.04 c_art=2.46 | Mechs: straight strike/effect
    - *Rule:* The gourd spits what it holds: a plain Physical hit.

### 4. Gear & Artifact Sets
- **Base `phi_kiem`** (Phi Kiếm, G4, el `hoa`, roles=weapon) | common_art=flying-sword-strike
- **Base `ho_lo`** (Hồ Lô, G4, el `hoa`, roles=weapon,utility) | common_art=gourd-spout
- **Base `dao_bao`** (Đạo Bào, G4, el `phong`, roles=body_gear) | common_ward=Qi-Scattering Robe (Tán Khí Bào) (force:220)
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `hoa` · **Targets (7):** 1 keystones, 6 notables
  - **KEYSTONE `8998` Fire Feeds Fire (Dĩ Hỏa Dưỡng Hỏa)**: stack_effect_pct +120 [hoa, debuff]; attack_pct +30 [hoa] | Effect **Fire Feeds Fire (Dĩ Hỏa Dưỡng Hỏa)**: Your Burn stacks on the foe never fall off while you hit it at least once every 3 s. Closes: Water arts you slot deal 50 % less. | **CLOSES (Downside):** arts of Water (Thủy) you slot deal 50 % less
  - `notable 693` **Fire Start (Hỏa Khởi)**: than_hon +1.33; attack_pct +6 [hoa]
  - `notable 695` **First Spark (Toại Hỏa)**: than_hon +1.33; art_speed_pct +10 [hoa]
  - `notable 700` **Fire Root (Hỏa Căn)**: attack_pct +6 [hoa]; resist_pct +150 [fire]
  - `notable 2219` **Scorching Sun (Liệt Nhật)**: attack_pct +6 [fire]; resist_pen_pct +60 [fire]
  - `notable 2494` **Sun Crow's Wing (Ô Dực)**: art_speed_pct +12.5 [hoa]; attack_pct +4.5 [hoa]
  - `notable 2511` **Cinder Petals (Tẫn Biện)**: resist_pct +150 [fire]; khi_huyet_pct +6.6
- **The Way:** canonical=`tieu_ngao` · facet=`Tiếu Tán (Laughing Off Malice)` · unlocked=`tieu_ngao` · scripted=`none`
  - **Way `tieu_ngao` (Tiếu Ngạo Đạo — Nhất Tiếu Phong Vân):** Way of Carefree Mirth. Laughing off heart demons and dread, audacious critical flair, and untethered swagger. (theme_stats: `art_speed_pct, crit_chance_pct, crit_damage_pct, evade_pct, linh_luc_on_crit_pct, soul_res_pct, tam_ma_resist_pct, timer_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `56201.3` (Global Rank `#32`, Realm Pct `35.0%`, vs Realm Median `0.976x`) · combat_proven=`True` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`6` · mechanic_arts=`6` · roles=`companion_summon, counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike` · distinct_mechanics=`charges, counters, debuff, effects, empower, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`sword` (2 layers) · enabler_layers=`3` · coherence=`30.8%` (`4` matched / `9` dead) · only_tag_stripped=`0` · mimic_rating=`trap`
- **Synergy Summary:** Sword · 2-layer synergy · 6 mechanic arts (7 roles) · 31% coherent · 35% realm Elo
- **Dead Scoped Mods:** `tree:693:attack_pct['hoa']; tree:695:art_speed_pct['hoa']; tree:700:attack_pct['hoa']; tree:8998:stack_effect_pct['hoa', 'debuff']; tree:8998:attack_pct['hoa']; tree:2219:attack_pct['fire']`
- **Next Build Level Gaps (blocking BL6):** `lv6_tag_baseline` (gear): Clean tag coherence baseline (synergy_coherence >=0.65) [coherence=31% (4/13)]

---

## #50 — Tiêu Lạc Anh (蕭落英) [`tieu_lac_anh`] · Group: `flagged_trap`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 2) · Age 108y · Sex `F` · Tier `A` · HEROINE · CL `8` / BL `5`
- **Name Gloss:** Falling Sunset Petals — swift crimson blade across the evening clouds
- **Sect / Rank / Role:** Lạc Hà Tông (trung/great; Sect of the Drifting Sunset Clouds) | Rank: chan_truyen | Role: Sunset-Edge Sword Duelist & Pavilion Strategist of Lạc Hà Tông; commands the mountain seat's Crimson-Sash flying patrol and drills border champions
- **Wants:** To keep Lạc Hà Tông's sword edge razor-keen after the move up the mountain so merchant prosperity never turns the sect soft — and to trade honest full-force strokes with an opponent who never pulls a blow.
- **Secret:** She secretly fears she relies too much on reckless forward momentum to mask a childhood injury along her lower meridian from the old Cô Vụ Đảo sea-raids, and refuses to let anyone stand directly at her left shoulder in formation unless she trusts them with her life.
- **Authored Build Thesis (`build_note`):** Explodes across the sparring terrace in cascading Sunset-Edge sword arcs, breaking hesitant guards before they can settle into defense.
- **Traits:** `personality`: Brave: khi_huyet_pct +4; evade_pct -1.6; Arrogant: mi_luc +2.4; tam_ma_resist_pct -1.6; Honest: tam_ma_resist_pct +1.6; stealth -1.6 | `calling`: Duelist: evade_pct +0.8; tam_ma_resist_pct -0.8 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Sect-raised: Taken in as a child; the sect is the only home they know. (cultivation_speed_pct +3) | `talent`: Beautiful (T2): Charm (mị lực) gift. (mi_luc +12); Brilliant (T2): Comprehension (ngộ tính) gift. (ngo_tinh +12; cultivation_speed_pct +3) | `path`: Sword heart: Has become one with the sword; thinks in cuts. (attack_pct +6 [sword]; crit_chance_pct +3) | `lifestyle`: Duel-seeker: Travels to fight the strong; collects defeats as gladly as wins. (attack_pct +2)

### 2. Stats & Foundation
- **Archetype:** `kiem_tu` · **Root Elements:** hoa:76, kim:66, tho:52 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:78, can_cot:74, than_hon:70, khi_van:72, dao_tam:78, mi_luc:84
- **Skills:** tran_phap:3

### 3. Techniques & Unlocked Combat Arts
- **MAIN `sunset-cloud-canon`** — Drifting Sunset Cloud True Canon (Lạc Hà Chân Kinh) (Tier 3, Layer 10/15) | Passives/Bonuses: khi_huyet_pct +12; defense_pct +12; tam_ma_resist_pct +10; khi_huyet_pct +6.6; health_regen_inc_pct +13.3; dao_tam +1.33; breakthrough_chance +0.8; stack_effect_pct +14 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; attack_pct +8 [tho]; linh_luc_regen_inc_pct +14 | Unlocks: `the-sunset-clouds-fly-with-the-lone-duck, sinking-weight, second-spring, last-light-on-the-field`
  - *Tech Effect* **The Glow Deepens (Hà Thâm)**: Drifting Sunset Cloud True Canon (passive art, layer 3, authored wish d3): your glow clock is the fight's time plus 1.5 s per damaging blow taken this fight (approximating 1 s per 2 % max health lost to blows; healing never lowers it). For every 6 s on your glow clock, your Earth arts deal 4 % more damage, with no cap.
- **AUX_1 `hundred-blades-canon`** — Hundred-Blades Canon (Bách Nhận Kinh) (Tier 1, Layer 8/9) | Passives/Bonuses: linh_luc_pct +12; damage_more +3 [kim]; stack_duration_pct +10 [kim]; status_duration_pct +15 [curse]; crit_chance_pct +4 [kim]; art_speed_pct +7 [kim] | Unlocks: `needle-rain, flying-blade-retinue, sundering-wedge`
- **AUX_2 `long-sky-one-colour`** — Autumn Water and the Long Sky (Thu Thủy Trường Thiên Kinh) (Tier 2, Layer 8/12) | Passives/Bonuses: khi_huyet_pct +10; defense_pct +10 | Unlocks: `quarry-offering, one-colour, geese-startled-by-the-cold`
  - *Tech Effect* **Geese Line**: Standard of the First File (d17): while the standard stands (+8) and while Geese Stance holds (+8), you gain +8 block rating for each anchor of the file.
- **Unlocked Combat Arts (11 total):**
  - `the-sunset-clouds-fly-with-the-lone-duck` (The Sunset Clouds Fly with the Lone Duck (Lạc Hà Cô Vụ Tề Phi), from `tech:sunset-cloud-canon`) — `elem/earth` tags=[earth,formation] cd=4s cost=0.05 c_art=0 | Mechs: states=[sunset-cloud]; counters=[sunset_cloud,glow_clock]; guards(1); triggers=[art_fired,art_fired,pulse,pulse,pulse,pulse,pulse,was_hit]
    - *Rule:* Raises a glowing cloud (a Field) for 10 s (enters the Sunset Cloud Field stance if you hold no other stance, so it never overwrites Mountain Stance). Each second while the cloud stands, the foe gains 1 Earth stack (10 s) and you heal 1 % of your health; at 5 or more Earth stacks on the foe, it also takes 1 Slowed Time (2 s). Also keeps your glow clock: +1 s each second of the fight plus +1.5 s per damaging blow taken (never wound back by healing).
  - `sinking-weight` (Sinking Weight (Trầm Trọng Ấn), from `tech:sunset-cloud-canon`) — `elem/earth` tags=[earth,seal,weight] cd=6s cost=0.06 c_art=2.6 | Mechs: debuff=3stk/6s; steps(2); triggers=[step_unlocked]
    - *Rule:* An Earth seal that lays 3 Earth stacks on the foe. Fired again it spends 6 of them for a heavier hit and 2 Slowed Time (or opens on 4 Strata), then spends 9 for a 3.5 times hit, 3 more Slowed Time and a 2 s delay on every foe art (or opens in Mountain Stance, or on a foe already Slowed 4 deep).
  - `second-spring` (Second Spring (Tái Xuân), from `tech:sunset-cloud-canon`) — `elem/wood` tags=[wood,heal,spring] cd=8s cost=0.05 c_art=0 c_heal=2.5 | Mechs: steps(2); counters=[spring,seed]; guards(1); triggers=[heal_restored,heal_restored]
    - *Rule:* Heals you when you are at 95 % health or less. Every heal from a healing art counts a Spring, and at 3 Springs your last art fires again at 40 % (once more per further 3), resetting the count. Fired with 6 Wood stacks, 2 Seeds or in Rooted Form it heals more and strikes; the firing after that, with 3 Springs or you at 40 % health or less, heals hugely, strikes for a great hit and fires your last art again in full.
  - `last-light-on-the-field` (Last Light on the Field (Tàn Chiếu Điền), from `tech:sunset-cloud-canon`) — `phys/earth` tags=[earth,heavy] cd=7s cost=0.06 c_art=1.8 | Mechs: counters=[glow_clock]; guards(1); triggers=[art_fired]
    - *Rule:* Calls the cloud down on the foe. Cannot fire until 10 s on your glow clock (or fight time), unless the foe carries 10 or more Earth stacks. Consumes all Earth debuff stacks on the foe and deals 12 % more Earth damage per stack consumed, with no cap.
  - `needle-rain` (Needle Rain (Châm Vũ), from `tech:hundred-blades-canon`) — `phys/metal` tags=[metal,needle,split] cd=8s cost=0.05 c_art=0.35 | Mechs: statuses=[bleed(4s)]; split=[0.2, 0.2, 0.2, 0.2, 0.2, 0.2]; triggers=[crit]
    - *Rule:* Throws 6 needles of a fifth of the hit each, and every needle rolls its own crit and lays Bleed. Each crit needle also lays a Metal debuff stack (+1.8 % Physical damage taken) for 8 s.
  - `flying-blade-retinue` (Flying Blade Retinue (Phi Nhận Trận), from `tech:hundred-blades-canon`) — `phys/metal` tags=[metal,sword,summon] cd=9s cost=0.06 c_art=0.6 | Mechs: empower(2); triggers=[art_fired,hit_landed]
    - *Rule:* Sends a flying sword that strikes every 2 s for 12 s; each firing adds another, with no cap on how many fly, and every blade hit lays a Metal debuff stack on the foe for 6 s. With 4 Metal stacks on the foe it breaks up to 12 of them, each 3 broken launching one more blade, and the firing hits 3 times as hard; the same blow lands without breaking if the foe is Sundered twice and you fired another art of this canon within 4 s or hold 8 Metal buff stacks.
  - `sundering-wedge` (Sundering Wedge (Liệt Thạch Tiết), from `tech:hundred-blades-canon`) — `phys/metal` tags=[metal,seal,curse,wedge] cd=5s cost=0.04 c_art=0.45 | Mechs: steps(2); statuses=[sundered(9s)]
    - *Rule:* A Physical hit that lays 2 Sundered (-150 resistance points a stack, up to 3) for 6 s. Fired into a foe already at 2 Sundered, or with another art of this canon fired that pulse, it cracks them open: 2.5 times the force and Exposed for 3 pulses. The firing after that, with the foe at 2 Sundered and either 6 Metal stacks on it or another canon art fired that pulse, breaks up to 12 stacks (each 3 broken a free 0.6 hit) for 4 times the force and Exposed again.
  - `quarry-offering` (Quarry Offering (Thạch Tế), from `tech:long-sky-one-colour`) — `elem/earth` tags=[earth,heavy,offering] cd=5s cost=0.08 c_art=0.8 | Mechs: buff=2stk/10s; steps(2); hp_cost=0.07; triggers=[art_fired,always,step_unlocked,step_unlocked]
    - *Rule:* Costs 7 % of your health as well as linh lực, gives 8 Earth stacks for 15 s, and every 5 Earth stacks you hold make your Earth hits deal 3 % more (no cap). Fired again with 8 stacks it spends 8 for a 1.8 times hit and heals 5 %; then with 14 stacks and either 3 deep-vein arts in 8 s or under 40 % health it spends 14 for a 4.5 times Sundering hit and heals 10 %.
  - `one-colour` (One Colour (Nhất Sắc), from `tech:long-sky-one-colour`) — `elem/earth` tags=[earth,formation] cd=6s cost=0.05 c_art=0 | Mechs: states=[one-colour]; counters=[one_colour]; guards(1); triggers=[art_fired,art_fired,pulse,pulse,pulse,always,art_fired]
    - *Rule:* A field 12 s long (enters One Colour Field if you hold no other stance): you gain +15 % evasion (foes lose 15 % accuracy) while the field holds, and your Earth arts strike again for 30 % of their damage.
  - `geese-startled-by-the-cold` (Geese Startled by the Cold (Nhạn Trận Kinh Hàn), from `tech:long-sky-one-colour`) — `elem/earth` tags=[earth,formation,ward] cd=5s cost=0.03 c_art=0 | Mechs: counters=[geese_cold]; guards(1); triggers=[art_fired,always,was_hit]
    - *Rule:* Raises a ward (4 % of maximum health) and braces the formation for the fight: while your field is up, you take 8 % less damage, your Earth debuffs last 25 % longer (+2 s on 8 s stacks), and once per pulse 15 % of a damaging blow is mended immediately (standing 1v1 approximation of the held-damage line).
  - `flying-sword-strike` (Flying Sword Strike (Phi Kiếm Trảm), from `base_weapon:phi_kiem`) *(base-weapon rolled)* — `phys/-` tags=[sword,artifact,quick] cd=2s cost=0.03 c_art=1.97 | Mechs: straight strike/effect
    - *Rule:* The sword leaves the hand and cuts: a plain quick Physical hit.

### 4. Gear & Artifact Sets
- **Base `phi_kiem`** (Phi Kiếm, G3, el `hoa`, roles=weapon) | common_art=flying-sword-strike
- **Base `dao_bao`** (Đạo Bào, G3, el `hoa`, roles=body_gear) | common_ward=Qi-Scattering Robe (Tán Khí Bào) (force:220)
- **Base `nhan`** (Nhẫn, G3, el `kim`, roles=ring)
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `hoa` · **Targets (6):** 1 keystones, 5 notables
  - **KEYSTONE `8998` Fire Feeds Fire (Dĩ Hỏa Dưỡng Hỏa)**: stack_effect_pct +120 [hoa, debuff]; attack_pct +30 [hoa] | Effect **Fire Feeds Fire (Dĩ Hỏa Dưỡng Hỏa)**: Your Burn stacks on the foe never fall off while you hit it at least once every 3 s. Closes: Water arts you slot deal 50 % less. | **CLOSES (Downside):** arts of Water (Thủy) you slot deal 50 % less
  - `notable 695` **First Spark (Toại Hỏa)**: than_hon +1.33; art_speed_pct +10 [hoa]
  - `notable 700` **Fire Root (Hỏa Căn)**: attack_pct +6 [hoa]; resist_pct +150 [fire]
  - `notable 2219` **Scorching Sun (Liệt Nhật)**: attack_pct +6 [fire]; resist_pen_pct +60 [fire]
  - `notable 2494` **Sun Crow's Wing (Ô Dực)**: art_speed_pct +12.5 [hoa]; attack_pct +4.5 [hoa]
  - `notable 2511` **Cinder Petals (Tẫn Biện)**: resist_pct +150 [fire]; khi_huyet_pct +6.6
- **The Way:** canonical=`kiem` · facet=`Kiếm Ý (Sword Intent)` · unlocked=`kiem` · scripted=`none`
  - **Way `kiem` (Kiếm Đạo — Kiếm Tâm Thông Minh):** The Sword — a Sword Heart, Clear and Bright. Precision blades, flying swords, cold steel, edge body, and unmoving sword intent. (theme_stats: `accuracy_pct, art_cost_pct, art_speed_pct, artifact_attack_pct, attack_pct, block_rating, body_shield_pct, crit_chance_pct, crit_damage_pct, khi_huyet_pct, pierce_pct, soul_res_pct, tam_ma_resist_pct, than_thuc_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `36218.1` (Global Rank `#128`, Realm Pct `57.6%`, vs Realm Median `1.024x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`10` · mechanic_arts=`10` · roles=`companion_summon, counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, counters, debuff, effects, empower, guards, heal, hp_cost, split, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`debuff` (3 layers) · enabler_layers=`3` · coherence=`50.0%` (`8` matched / `8` dead) · only_tag_stripped=`0` · mimic_rating=`trap`
- **Synergy Summary:** Debuff · 3-layer synergy · 10 mechanic arts (9 roles) · 50% coherent · 58% realm Elo
- **Dead Scoped Mods:** `tree:695:art_speed_pct['hoa']; tree:700:attack_pct['hoa']; tree:8998:stack_effect_pct['hoa', 'debuff']; tree:8998:attack_pct['hoa']; tree:2219:attack_pct['fire']; tree:2219:resist_pen_pct['fire']`
- **Next Build Level Gaps (blocking BL6):** `lv6_tag_baseline` (gear): Clean tag coherence baseline (synergy_coherence >=0.65) [coherence=50% (8/16)]

---
