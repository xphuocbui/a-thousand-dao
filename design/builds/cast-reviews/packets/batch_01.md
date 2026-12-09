# Pilot 50 Ground-Truth Build Review Packets — `batch_01` (Builds #01–#25)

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

## Index (25 Builds in `batch_01`)
| # | ID | Name | Group | Realm | BL | CL | Elo (Realm%) | Coh | Strip | Mimic |
|---:|---|---|---|---|---:|---:|---|---:|---:|---|
| 01 | `mac_quy_khu` | Mạc Quy Khư | `apex_lv9` | `hoa_than` | 9 | 9 | 113201 (100%) | 100% | 0 | `apex` |
| 02 | `tu_nhat_minh` | Từ Nhật Minh | `apex_lv9` | `nguyen_anh` | 9 | 7 | 86613 (100%) | 100% | 0 | `apex` |
| 03 | `nhiep_tan_sa` | Nhiếp Tẫn Sa | `apex_lv9` | `nguyen_anh` | 9 | 7 | 65861 (88%) | 100% | 0 | `apex` |
| 04 | `su_hoanh_duc` | Sử Hoành Dực | `apex_lv9` | `nguyen_anh` | 9 | 7 | 62654 (72%) | 100% | 0 | `apex` |
| 05 | `dam_tung_lai` | Đàm Tùng Lại | `apex_lv9` | `nguyen_anh` | 9 | 8 | 62449 (70%) | 100% | 0 | `apex` |
| 06 | `doan_thuong_hai` | Đoạn Thương Hải | `apex_lv9` | `nguyen_anh` | 9 | 8 | 57861 (60%) | 100% | 0 | `apex` |
| 07 | `thang_vo_ta` | Thang Vô Tạ | `apex_lv9` | `ket_dan` | 9 | 8 | 35483 (51%) | 100% | 3 | `apex` |
| 08 | `han_tu_nguu` | Hàn Tử Ngưu | `apex_lv9` | `hoa_than` | 9 | 9 | 102508 (33%) | 100% | 0 | `apex` |
| 09 | `ung_hac_minh` | Ung Hạc Minh | `apex_lv9` | `ket_dan` | 9 | 8 | 40878 (79%) | 94% | 0 | `apex` |
| 10 | `ho_tung_nguyet` | Hồ Tùng Nguyệt | `apex_lv9` | `ket_dan` | 9 | 7 | 42199 (84%) | 88% | 0 | `apex` |
| 11 | `doan_thanh_lang` | Đoàn Thanh Lãng | `mastercraft_lv8` | `ket_dan` | 8 | 6 | 46389 (93%) | 100% | 0 | `high` |
| 12 | `hung_phan_vu` | Hùng Phần Vũ | `mastercraft_lv8` | `ket_dan` | 8 | 7 | 46389 (93%) | 100% | 0 | `high` |
| 13 | `quan_hoai_son` | Quản Hoài Sơn | `mastercraft_lv8` | `nguyen_anh` | 8 | 7 | 67432 (92%) | 100% | 0 | `high` |
| 14 | `thai_le_tuyet` | Thái Lê Tuyết | `mastercraft_lv8` | `ket_dan` | 8 | 8 | 40720 (78%) | 100% | 0 | `high` |
| 15 | `khuat_dinh_cuong` | Khuất Định Cương | `mastercraft_lv8` | `nguyen_anh` | 8 | 7 | 60455 (68%) | 100% | 0 | `high` |
| 16 | `diep_to_quyen` | Diệp Tố Quyên | `mastercraft_lv8` | `ket_dan` | 8 | 6 | 35662 (52%) | 100% | 0 | `high` |
| 17 | `tham_bac_than` | Thẩm Bắc Thần | `mastercraft_lv8` | `nguyen_anh` | 8 | 8 | 57456 (45%) | 100% | 0 | `high` |
| 18 | `chau_phi_van` | Châu Phi Vân | `mastercraft_lv8` | `ket_dan` | 8 | 7 | 35379 (50%) | 96% | 0 | `high` |
| 19 | `manh_da_vu` | Mạnh Dạ Vũ | `mastercraft_lv8` | `nguyen_anh` | 8 | 9 | 57782 (57%) | 95% | 0 | `high` |
| 20 | `phan_vat_hoa` | Phan Vật Hoa | `mastercraft_lv8` | `nguyen_anh` | 8 | 8 | 56619 (38%) | 94% | 0 | `high` |
| 21 | `nghe_hong_dau` | Nghê Hồng Đậu | `mastercraft_lv8` | `ket_dan` | 8 | 6 | 48129 (96%) | 93% | 0 | `high` |
| 22 | `hinh_trong_son` | Hình Trọng Sơn | `mastercraft_lv8` | `ket_dan` | 8 | 7 | 42513 (85%) | 91% | 0 | `high` |
| 23 | `do_tinh_ha` | Đỗ Tinh Hà | `mastercraft_lv8` | `nguyen_anh` | 8 | 7 | 57517 (50%) | 90% | 0 | `high` |
| 24 | `ve_van_co` | Vệ Văn Cơ | `mastercraft_lv8` | `ket_dan` | 8 | 8 | 36614 (59%) | 90% | 0 | `high` |
| 25 | `thoi_khinh_hong` | Thôi Khinh Hồng | `mastercraft_lv8` | `hoa_than` | 8 | 8 | 109242 (67%) | 86% | 0 | `high` |

---

## #01 — Mạc Quy Khư (莫歸墟) [`mac_quy_khu`] · Group: `apex_lv9`

### 1. Character & Lore Context
- **Identity:** Realm `hoa_than` (Hóa Thần stage 2) · Age 1440y · Sex `M` · Tier `A` · CL `9` / BL `9`
- **Name Gloss:** Quy khư is the abyss at the sea's end where all waters return (Liệt Tử)
- **Sect / Rank / Role:** Unaffiliated / Rogue | Rank: - | Role: The oldest living person (age 1,440): a hermit on Dục Nhật Đảo by the gate of Phù Tang Cảnh, who remembers the world before the sects and answers one question a year
- **Wants:** To give the true answer to one person who will not use it, and to carry the vase back through the gate of Phù Tang Cảnh before he dies.
- **Secret:** He did not survive his tribulation; the vase did. The Quy Khư Bình drank the bolts meant for him, and what it spilled became the realm of fire and snow. In 699 he told Hoắc Hàn Quang to meet heaven with empty hands, because the truth would have sent every Nguyên Anh alive after the vase. Hoắc left his sword in his cave, and the lightning killed him. Mạc has slept through most of the last three springs, and he does not know that the year's questions have still been answered.
- **Authored Build Thesis (`build_note`):** The oldest man alive: a Primordial Chaos root from before the sects, Hundred Arts Sage Canon at layer 15, Five-Element Generating Cycle (Before Heaven, Water Begets Wood, Wood Begets Fire, Sun and Rain, Ageless Pine) braced by Earthen Armour and Keen Edge, Ice and Fire converging in the Abyss to wither foes, time held still, and a clay vase that takes the blow he cannot.
- **Traits:** `personality`: Reclusive: stealth +1.6; travel_speed_pct -8; Patient: cultivation_speed_pct +1; travel_speed_pct -8; Humble: tam_ma_resist_pct +1.6; mi_luc -2.4 | `calling`: Wanderer: travel_speed_pct +4; mission_income_pct -1.7 | `fate_given`: Spirit-eyed: than_hon +2.66; world_price: soul-devouring hunts against them ×1.5 | `upbringing`: Wild-raised: Raised by hunters or beasts in the wilds; reads tracks before letters. (companion_health_pct +6; travel_speed_pct +4) | `talent`: Vast-souled (T3): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +20; soul_res_pct +12; than_thuc_pct +6); Dao-hearted (T3): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +20; tam_ma_resist_pct +12) | `path`: Tribulation survivor: Faced heaven's lightning and lived (crossing a great gate or surviving a failed wave). (khi_huyet_pct +4; status_resist_pct +4); Long-secluded: Spent decades in closed-door cultivation; deep, out of date, awkward. (cultivation_speed_pct +4; mi_luc -4) | `lifestyle`: Gardener: Tends spirit herbs with love; talks to them. (herb_growth_pct +8) | `coping`: Hides in seclusion: Copes by closing the door and refusing the world. (cultivation_speed_pct +2; mi_luc -4)

### 2. Stats & Foundation
- **Archetype:** `tan_tu` · **Root Elements:** kim:62, moc:64, thuy:74, hoa:66, tho:60 · **Variant Roots:** hon_don:86, bang:50, quang:44
- **Thiên Phú (6 stats):** ngo_tinh:90, can_cot:86, than_hon:92, khi_van:74, dao_tam:94, mi_luc:40
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `hundred-arts-sage-canon`** — Hundred Arts Sage Canon (Bách Pháp Hiền Kinh) (Tier 3, Layer 15/15) | Passives/Bonuses: attack_pct +16; khi_huyet_pct +16; linh_luc_pct +18; attack_pct +14; stack_effect_pct +18; stack_duration_pct +20; art_speed_pct +14; healing_pct +14; ward_efficiency_pct +12 | Unlocks: `exposing-thread, shearing-palm, chaos-bolt, ash-rebirth`
  - *Tech Effect* **Before the Sects**: Hundred Arts Sage Canon: every 2 s when you fire an art, lay 2 Ice and 2 Fire debuff stacks (8 s) on the foe, restore 4 % maximum health and 4 % maximum linh lực, and gain +15 incoming damage dampening for 3 s.
  - *Tech Effect* **All Rivers Return to the Abyss**: Hundred Arts Sage Canon: gain +20 % more damage and +100 penetration; while the foe carries at least 6 Ice debuff stacks and at least 6 Fire debuff stacks, gain an additional +30 % more damage, +100 penetration, and +25 incoming damage dampening, and landing a hit inflicts 1 stack of Withering for 3 s (4 s cooldown).
- **AUX_1 `stilled-hour-sutra`** — Stilled Hour Sutra (Đình Thời Kinh) (Tier 3, Layer 15/15) | Passives/Bonuses: linh_luc_pct +18; tam_ma_resist_pct +12; khi_huyet_pct +12; stack_duration_pct +15; stack_effect_pct +11; art_speed_pct +12 [cold]; status_duration_pct +15; body_shield_pct +5; healing_pct +8; attack_pct +4.5 [cold] | Unlocks: `sleet-volley, stilled-instant, shattering-mantle, frozen-marrow-pact`
- **AUX_2 `ashen-phoenix-canon`** — Ashen Phoenix Canon (Hôi Phượng Điển) (Tier 2, Layer 12/12) | Passives/Bonuses: khi_huyet_pct +10; tam_ma_resist_pct +8; damage_more +4 [over_time, hoa]; attack_pct +8 [over_time, hoa]; healing_pct +10; leech_health_pct +10; stack_effect_pct +10; status_duration_pct +10 [curse] | Unlocks: `blood-fed-pyre, heat-haze, ash-rebirth`
- **Unlocked Combat Arts (10 total):**
  - `exposing-thread` (Exposing Thread (Hiển Tuyến), from `tech:hundred-arts-sage-canon`) — `elem/-` tags=[chaos,curse,cheap] cd=3s cost=0.03 c_art=1.55 | Mechs: statuses=[exposed(3s)]
    - *Rule:* A chaos hit that applies Exposed: −100 points of all resistance for 3 pulses.
  - `shearing-palm` (Shearing Palm (Cắt Xé Chưởng), from `tech:hundred-arts-sage-canon`) — `elem/-` tags=[force,palm,heavy] cd=3s cost=0.05 c_art=2.7 | Mechs: convert=chaos(50%); triggers=[crit]
    - *Rule:* A force palm of which half becomes Chaos: that half meets Chaos resistance and passes shields, the other half meets Force defence. When it crits, the palm tears again for a 1.8 chaos hit.
  - `chaos-bolt` (Chaos Bolt (Hỗn Độn Tiễn), from `tech:hundred-arts-sage-canon`) — `elem/-` tags=[chaos,bolt] cd=2s cost=0.03 c_art=1.97 | Mechs: straight strike/effect
    - *Rule:* A plain chaos bolt: only Chaos or all resistance cuts it.
  - `ash-rebirth` (Ash Rebirth (Tro Tàn Tái Sinh), from `tech:hundred-arts-sage-canon`) — `elem/fire` tags=[fire,seal,ash] cd=5s cost=0.04 c_art=1.5 | Mechs: debuff=3stk/6s; steps(1); counters=[ash]; triggers=[tick_dealt,down,refused,step_unlocked]
    - *Rule:* A Fire hit that lays 3 Burn stacks. Every Burn tick you deal gathers Ash (no cap); once per fight, with 3 Ash or more, you refuse to go Down and rise healed for 3 % of your health per Ash. With 6 Ash or below 35 % health, and either 20 Burn on the foe or two Ashen Phoenix arts in 3 s, it becomes a Phoenix Pyre: five times the hit, 8 Burn stacks and a 10 % heal, spending 6 Ash.
  - `sleet-volley` (Sleet Volley (Tuyết Vũ Tiễn), from `tech:stilled-hour-sutra`) — `elem/ice` tags=[cold,needle,quick] cd=6s cost=0.03 c_art=1.8 | Mechs: charges=3; split=[0.2, 0.2, 0.2, 0.2, 0.2]; triggers=[hit_landed,crit]
    - *Rule:* Holds 3 charges; each firing throws 5 icicles, and every icicle that lands lays 1 Ice stack for 8 s, 2 more if it crits. A spent charge returns after the minimum cooldown, all of them after the full cooldown.
  - `stilled-instant` (Stilled Instant (Đình Thời Ấn), from `tech:stilled-hour-sutra`) — `elem/ice` tags=[cold,seal,stilled] cd=8s cost=0.05 c_art=1 | Mechs: steps(2); statuses=[slowed_time(3s)]; triggers=[hit_landed]
    - *Rule:* Hits and lays Slowed Time; every full 10 Ice stacks on the foe also freeze 0.5 s onto every art timer they have. Fired again against 2 Slowed Time, 10 Ice stacks or two arts of its sutra this pulse, time stops harder (bigger hit, slowest art delayed); a third firing against 15 Ice stacks and either 3 Slowed Time or two sutra arts this pulse eats 10 stacks and delays every art by 2 s.
  - `shattering-mantle` (Shattering Mantle (Toái Băng Giáp), from `tech:stilled-hour-sutra`) — `elem/ice` tags=[cold,ward,mantle] cd=6s cost=0.05 c_art=0 | Mechs: steps(2); triggers=[art_fired,shield_broken,shield_broken]
    - *Rule:* Raises a body shield of 20 % of your health; when it breaks it bursts for a cold hit and 12 Ice stacks, and again for more against a foe with 10 Ice stacks. Fired again with a shield standing, at half health or against 6 Ice stacks it slams down as a huge strike and thickens the shield; a third firing with 12 Ice stacks on the foe and either a shield standing or two arts of its sutra this pulse eats those stacks for a bigger slam and a new shield.
  - `frozen-marrow-pact` (Frozen Marrow Pact (Cốt Băng Khế), from `tech:stilled-hour-sutra`) — `elem/ice` tags=[cold,pact,costly] cd=3s cost=0.02 c_art=1.5 | Mechs: hp_cost=0.06; triggers=[art_fired]
    - *Rule:* Pay 6 % of your health along with a little linh lực to strike. For every 5 Ice stacks on the foe it adds a cold free hit and heals you 1 %, so the colder they are the more the pact gives back.
  - `blood-fed-pyre` (Blood-Fed Pyre (Huyết Dưỡng Hỏa), from `tech:ashen-phoenix-canon`) — `elem/fire` tags=[fire,heavy,pyre] cd=4s cost=0.02 c_art=2.2 | Mechs: hp_cost=0.05; triggers=[always,hit_landed]
    - *Rule:* Costs 5 % of your health besides a little linh lực. It deals 8 % more for every 10 % of health you are missing and returns 15 % of its damage as health.
  - `heat-haze` (Heat Haze (Nhiệt Phù Chướng), from `tech:ashen-phoenix-canon`) — `elem/fire` tags=[fire,seal,haze] cd=7s cost=0.04 c_art=1.4 | Mechs: debuff=3stk/6s; steps(1); statuses=[slowed_time(3s)]; triggers=[tick_dealt]
    - *Rule:* A Fire hit that lays 3 Burn stacks for 6 s and 1 Slowed Time. While the foe carries 25 Burn stacks or more, each Burn tick adds another Slowed Time (at most once a pulse). With 25 Burn on the foe, or a foe low on linh lực, or 2 Slowed Time on it, or another Ashen Phoenix art fired in the last 3 s, it becomes a Stifling Heat: three and a half times the hit, 2 more Slowed Time, and up to 25 Burn stacks are burnt off to delay everything the foe has.
- **Equipped Reserve Arts:**
  - `force-chaos-still-reflection` (Still Reflection (Tĩnh Ảnh), from `force-chaos-primordial-mirror`, reserve=0.15) grants=[status_resist_pct +20] — *Rule:* While reserved, you resist the statuses and debuffs the enemy lays on you, as the mirror shows only what is.

### 4. Gear & Artifact Sets
- **Named `force-chaos-primordial-mirror`** — Mirror of Primordial Chaos (Hỗn Nguyên Kính) (G4, base `kinh`, el `hon_don`, fam `force-chaos`) [holder=An elder of a Chaos-root lineage at Nascent Soul or above; otherwise Lost in the ruins at the centre of the map(other)] | Mods: attack_pct +24 [chaos]; stack_effect_pct +25 [debuff]; status_duration_pct +15; linh_luc_pct +10; than_thuc_pct +4
  - *Item Effect* **Unmaking Glass (Hủy Nguyên Kính)**: Each hit you land strips 1 buff stack from the target, from its largest pile, at most once a pulse; each stack stripped counts as a status you landed. Closes: your own buff stacks last 25 % shorter. | **Closes:** Your own buff stacks last 25 % shorter.
- **Named `hs-quy-khu-vase`** — Vase of the Abyss (Quy Khư Bình) (G4, base `ho_lo`, el `thuy`, fam `water`) [unique, holder=mac_quy_khu(MATCH)] | Mods: linh_luc_pct +16; linh_luc_regen_inc_pct +14; resist_pct +15 [loi]; ward_efficiency_pct +12
  - *Item Effect* **Where All Waters Return**: Vase of the Abyss: once per fight, the first hit that leaves you at or below two-thirds health is poured into the vase instead (refunded in full); when you fall to half health or below, the vase spills 4 Ice and 4 Fire stacks onto the foe. At a Hóa Thần tribulation, the vase takes the lethal blow for its holder once.
- **Named `hs-unmoving-hour-bead`** — Bead of the Unmoving Hour (Bất Động Thời Châu) (G4, base `ngoc_boi`, el `-`, fam `general`) [unique, holder=mac_quy_khu(MATCH)] | Mods: than_thuc_pct +8; linh_luc_regen_inc_pct +16; status_duration_pct +16; soul_res_pct +14
- **Artifact Sets (Active & Partial):**
  - **What the Old Man Kept (Quy Khư Di Vật)** (`hs-what-the-old-man-kept`, 2/2 — COMPLETE) | Equipped: `hs-quy-khu-vase, hs-unmoving-hour-bead`
    - *Unlocked (2pc):* linh_luc_pct +8; status_duration_pct +8 | Effect **The World Before (Tiền Thế)**: What the Old Man Kept, full set (2 pieces): when the Vase of the Abyss spills, the foe's clock stops for 2 s while yours runs, and each art you fire in those 2 s lays 1 stack (6 s) of every element you own (Fire, Water, Earth, Metal, Wood, Ice, Light) on the foe.
    - *Set Story:* Not made together: a vase from the year 0 and a bead from 400, kept by one man, which have learned to work as one because nothing else has stayed with him that long. Hermits make no regalia; this is what a life leaves. He wears the Primordial Mirror beside them.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `hon_don` · **Targets (32):** 6 keystones, 26 notables
  - **KEYSTONE `9013` Water Begets Wood (Thủy Sinh Mộc)**: health_regen_pct +2.52; linh_luc_pct +25 | Effect **Water Begets Wood (Thủy Sinh Mộc)**: Your Water buff stacks also count as Wood buff stacks. Closes: Earth arts you slot deal 50 % less. | **CLOSES (Downside):** arts of Earth (Thổ) you slot deal 50 % less
  - **KEYSTONE `9016` Wood Begets Fire (Mộc Sinh Hỏa)**: attack_pct +37.5 [hoa]; health_regen_pct +2.52 | Effect **Wood Begets Fire (Mộc Sinh Hỏa)**: Your Wood buff stacks also count as Fire buff stacks. Closes: Metal arts you slot deal 50 % less. | **CLOSES (Downside):** arts of Metal (Kim) you slot deal 50 % less
  - **KEYSTONE `6619` Sun and Rain (Nhật Vũ)**: health_regen_inc_pct +83.3; linh_luc_regen_inc_pct +31.2 | Effect **Sun and Rain (Nhật Vũ)**: Your health regeneration also restores linh lực, at half the amount (as a share of each pool). Closes: maximum linh lực -30 %. | **CLOSES (Downside):** maximum linh lực -30 %
  - **KEYSTONE `9010` Earthen Armour (Thổ Giáp)**: body_shield_pct +58.8; defense_pct +20 | Effect **Earthen Armour (Thổ Giáp)**: After 3 s without being hit, your body shield refills 10 % a pulse. Closes: maximum linh lực -20 %. | **CLOSES (Downside):** maximum linh lực −20 % (`linh_luc_pct` −20)
  - **KEYSTONE `9002` Ageless Pine (Vạn Niên Tùng)**: health_regen_pct +2.52; khi_huyet_pct +41.6 | Effect **Ageless Pine (Vạn Niên Tùng)**: Your Wood buff stacks never fall off during a fight. Closes: Fire resistance -25. | **CLOSES (Downside):** Fire resistance −25 % (`resist_pct` [fire] −25)
  - **KEYSTONE `9000` Keen Edge (Lợi Phong)**: pierce_pct +25; crit_damage_pct +83.3 | Effect **Keen Edge (Lợi Phong)**: Your hits ignore the foe's block. Closes: your own block rating counts nothing. | **CLOSES (Downside):** your own block rating counts nothing
  - `notable 680` **Chaos Seed (Hỗn Độn Chủng)**: attack_pct +4; resist_pct +100
  - `notable 687` **Chaos Start (Hỗn Độn Khởi)**: attack_pct +4; khi_huyet_pct +6.6
  - `notable 681` **Primal Body (Nguyên Thân)**: khi_huyet_pct +6.6; linh_luc_pct +4
  - `notable 8191` **Before Form (Tiên Hình)**: attack_pct +4; khi_huyet_pct +6.6
  - `notable 8202` **Primal Edge (Nguyên Phong)**: attack_pct +6 [chaos]; resist_pen_pct +60 [chaos]
  - `notable 8197` **Before Heaven (Tiên Thiên Bát Quái)**: attack_pct +4; resist_pct +100 | Effect **Before Heaven (Tiên Thiên)**: Your damage and resistance grow with the number of elements your root owns: L5 +4 and resistance +40 per owned element, cap 5 elements.
  - `notable 8208` **Chaos Edge (Hỗn Độn Phong)**: attack_pct +7.5 [chaos]; crit_chance_pct +3
  - `notable 8296` **Return to Origin (Quy Nguyên)**: health_regen_inc_pct +16.6; healing_pct +6
  - `notable 8872` **Green Vein (Diệp Mạch)**: health_regen_inc_pct +13.3; health_regen_pct +0.4
  - `notable 8873` **Green Breath (Thanh Khí)**: health_regen_inc_pct +13.3; linh_luc_regen_inc_pct +5
  - `notable 8874` **Sunlit Leaf (Dương Diệp)**: health_regen_inc_pct +13.3; khi_huyet_pct +6.6
  - `notable 8902` **Fresh Green (Tân Lục)**: health_regen_inc_pct +13.3; healing_pct +8
  - `notable 6407` **Taproot (Chủ Căn)**: health_regen_pct +0.4; khi_huyet_pct +6.6
  - `notable 6403` **Taproot (Chủ Căn)**: health_regen_pct +0.4; khi_huyet_pct +6.6
  - `notable 8235` **Yang Within Yin (Âm Trung Dương)**: khi_huyet_pct +6.6; linh_luc_pct +4
  - `notable 8488` **Mountain Trail (Sơn Kính)**: resist_pct +100; khi_huyet_pct +6.6
  - `notable 5655` **World Tree (Kiến Mộc)**: health_regen_pct +0.5; health_regen_inc_pct +10
  - `notable 5649` **Deep Roots (Thâm Căn)**: health_regen_pct +0.4; khi_huyet_pct +6.6
  - `notable 5614` **Oak Grove (Tượng Lâm)**: khi_huyet_pct +6.6; health_regen_pct +0.4
  - `notable 5625` **Old Bark (Lão Bì)**: health_regen_pct +0.4; khi_huyet_pct +6.6
  - `notable 6304` **Green Grove (Thanh Lâm)**: health_regen_pct +0.4; khi_huyet_pct +6.6
  - `notable 6278` **Seedling (Ấu Miêu)**: khi_huyet_pct +6.6; health_regen_pct +0.4
  - `notable 6271` **Clinging Ivy (Phụ Đằng)**: khi_huyet_pct +6.6; health_regen_pct +0.4
  - `notable 8674` **Dark Current (Hắc Lưu)**: attack_pct +6 [chaos]; resist_pen_pct +60 [chaos]
  - `notable 8653` **Purple Edge (Tử Phong)**: crit_damage_pct +13.3; attack_pct +6 [chaos]
  - `notable 8573` **Void Edge (Hư Nhận)**: attack_pct +6 [chaos]; crit_chance_pct +4
- **The Way:** canonical=`hon_don` · facet=`Tiên Thiên (Before Heaven) / Vô Hình (Unformed)` · unlocked=`hon_don` · scripted=`none`
  - **Way `hon_don` (Hỗn Độn Đạo — Hồng Mông):** Primordial Chaos — the Primal Haze. Ward-bypassing Chaos damage, all-element Unformed arts, resistance-shredding Erosion, and merged Chaos stacks. (theme_stats: `attack_pct, crit_damage_pct, cultivation_speed_pct, element_affinity_pct, linh_luc_pct, linh_luc_regen_pct, ngo_tinh, resist_pen_pct, stack_duration_pct, stack_effect_pct, than_thuc_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `113200.8` (Global Rank `#1`, Realm Pct `100.0%`, vs Realm Median `1.036x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`11` · mechanic_arts=`9` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, charges, convert, counters, debuff, effects, heal, hp_cost, qi_restore, reserve, shield, split, statuses, steps`
- **Synergy & Coherence:** focal=`fire` (4 layers) · enabler_layers=`5` · coherence=`100.0%` (`15` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`apex`
- **Synergy Summary:** Fire · 4-layer synergy · 9 mechanic arts (8 roles) · 100% coherent · 100% realm Elo
- **Next Build Level Gaps (blocking BL10):** `lv10_authored_diagram` (tactics): Hand-authored Combat Formation Diagram (cast_builds.diagram, cast_builds.gd:236) [diagram=none]

---

## #02 — Từ Nhật Minh (徐日冥) [`tu_nhat_minh`] · Group: `apex_lv9`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 3) · Age 560y · Sex `M` · Tier `A` · CL `7` / BL `9`
- **Name Gloss:** Sun and Shade — the eclipse that hides the sun without extinguishing it
- **Sect / Rank / Role:** Thiên Xu Tông (trung/great; Sect of the Heavenly Pivot) | Rank: thai_thuong | Role: Secluded Grand Arbiter and Eclipse Watcher of Bắc Thần Điện; keeper of the Pivot's Sun-and-Shade mirror array
- **Wants:** To cross the threshold of Deity Transformation before the Compact fractures, so the Pivot still has a pillar no great sect dares test.
- **Secret:** He walked out of seclusion only once in two centuries, on the night of 1188, and stood behind the screen while Doãn Ngọc Hành borrowed the Weight; he did not stop the head, because his eclipse-mirror showed Thính Vũ's northern vanguard already marching if the Pivot yielded an inch of the Star Marrow Vein.
- **Authored Build Thesis (`build_note`):** Peak Nascent Soul Eclipse Grand Arbiter: blinds foes under an umbral veil then shatters them with blazing corona crits, carrying a 40% per-seed fate to ascend to Deity Transformation.
- **Traits:** `personality`: Calm: qi_deviation_pct -2.4; status_resist_pct -6; Reclusive: stealth +1.6; travel_speed_pct -8; Just: tam_ma_resist_pct +1.6; stealth -1.6 | `calling`: Strategist: escape_pct +1.2; cultivation_speed_pct -0.5 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat; Enlightened: cultivation_speed_pct +3.6; trigger: epiphany | `upbringing`: Scholar's child: Grew up among books and examinations; reads old script. (than_thuc_pct +4) | `talent`: Genius (T3): Comprehension (ngộ tính) gift. (ngo_tinh +20; cultivation_speed_pct +6); Dao-hearted (T3): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +20; tam_ma_resist_pct +12) | `path`: Long-secluded: Spent decades in closed-door cultivation; deep, out of date, awkward. (cultivation_speed_pct +4; mi_luc -4); Heart-demon victor: Slew their own heart demon at a breakthrough; calm where others break. (tam_ma_resist_pct +10) | `lifestyle`: Go player: Plays weiqi; sees ten moves ahead in politics too. (formation_power_pct +3)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** hoa:100, tho:100, thuy:100 · **Variant Roots:** quang:100, am:100
- **Thiên Phú (6 stats):** ngo_tinh:94, can_cot:88, than_hon:92, khi_van:86, dao_tam:92, mi_luc:78
- **Skills:** tran_phap:9, phu_luc:8

### 3. Techniques & Unlocked Combat Arts
- **MAIN `nhat_thuc_huyen_quang_kinh`** — Eclipse Profound Radiance Canon (Nhật Thực Huyền Quang Kinh) (Tier 3, Layer 15/15) | Passives/Bonuses: attack_pct +15; linh_luc_pct +20; khi_huyet_pct +15; attack_pct +18 [light]; attack_pct +18 [am]; damage_more +18; crit_chance_pct +10 [light]; crit_damage_pct +32 [light]; stack_effect_pct +20 [am, debuff]; stack_duration_pct +24 [am, buff]; evade_pct +10; defense_pct +24; ward_efficiency_pct +34; resist_pct +240; healing_pct +36; health_regen_pct +1.2; linh_luc_regen_inc_pct +24 | Unlocks: `umbral-eclipse-shroud, corona-lance-of-totality, penumbra-mirror-ward, twin-orb-convergence`
- **AUX_1 `am_anh_bi_thuat`** — Ám Ảnh Bí Thuật (Tier 1, Layer 9/9) | Passives/Bonuses: stealth +8 | Unlocks: `-`
- **Unlocked Combat Arts (6 total):**
  - `umbral-eclipse-shroud` (Umbral Eclipse Shroud (Ám Thực Sa Ảnh), from `tech:nhat_thuc_huyen_quang_kinh`) — `elem/dark` tags=[dark,am,chaos,eclipse] cd=3.5s cost=0.04 c_art=1.45 | Mechs: debuff=2stk/8s; buff=2stk/8s; counters=[eclipse_umbra]; triggers=[art_fired,hit_landed]
    - *Rule:* Draws the lunar umbra over the battlefield: a Darkness (Chaos) strike granting Veiled (2.5 s) and 2 Shadow Veil stacks (8 s), while inflicting 2 Shadow Erosion stacks (8 s), 1 Blinded stack (3.5 s), 1 Eroded stack (4 s), and banking 1 Umbra charge (8 s, cap 5).
  - `corona-lance-of-totality` (Corona Lance of Totality (Toàn Thực Nhật Miện Thương), from `tech:nhat_thuc_huyen_quang_kinh`) — `elem/-` tags=[light,quang,eclipse,pierce] cd=4.5s cost=0.055 c_art=2.85 | Mechs: empower(2); counters=[eclipse_umbra]; convert=light(100%); bypass=0.25; triggers=[always,hit_landed]
    - *Rule:* A piercing Solar Corona lance (Light) bypassing 25% of enemy ward shields and dealing +4% more damage per Shadow Erosion stack on the foe (up to +32%). Against a Blinded foe with 2+ Shadow Erosion stacks it splits into twin beams at 1.65x force; spending 2 Umbra charges against a Blinded foe unleashes Full Totality at 2.15x force and 45% ward bypass. Crits restore 3% max linh lực and cleanse 1 debuff stack.
  - `penumbra-mirror-ward` (Penumbra Mirror Stance (Bán Ảnh Kính Giới), from `tech:nhat_thuc_huyen_quang_kinh`) — `elem/dark` tags=[dark,light,quang,am,ward,eclipse] cd=6s cost=0.04 c_art=0 c_heal=0.65 | Mechs: counters=[penumbra_mirror]; triggers=[art_fired,always,evaded]
    - *Rule:* Raises a 5 s Penumbra Mirror ward posture, healing and raising a 14% max-HP eclipse ward shield while granting Veiled (3 s), 2 Shadow Veil stacks (8 s), +18% evade, +24% ward efficiency, and +14% incoming damage dampening. Evading an attack during this posture reflects a counter Light flare (c 0.75) that applies 1 Blinded stack (3 s), restores 3% max linh lực, and heals 2.5% max health (once per 1.2 s).
  - `twin-orb-convergence` (Twin-Orb Convergence (Nhật Nguyệt Quy Nguyên), from `tech:nhat_thuc_huyen_quang_kinh`) — `elem/dark` tags=[light,dark,quang,am,eclipse,heavy] cd=7s cost=0.06 c_art=3.1 | Mechs: empower(1); convert=light(60%); split=[0.5, 0.5]; triggers=[hit_landed,always]
    - *Rule:* Converges Solar Light and Lunar Darkness into twin hybrid strikes (60% Light, 40% Chaos) that inflict 2 Shadow Erosion stacks (8 s), 1 Blinded stack (3.5 s), and siphon 2.5% of the foe's max linh lực. Gains +10% crit chance and +25% crit damage against Blinded foes while holding 2+ Shadow Veil stacks; at 3+ Shadow Veil stacks against a Blinded foe, detonates at 1.6x force with 35% ward bypass.
  - `eclipse-heaven-light-slash` (Eclipse Heaven-Light Slash (Nhật Thực Thiên Quang Trảm), from `item:nhat_thuc_thien_quang_kiem`) — `elem/dark` tags=[light,dark,quang,am,sword,eclipse,pierce] cd=4s cost=0.05 c_art=2.65 | Mechs: empower(1); convert=light(65%); bypass=0.25; triggers=[hit_landed,crit,evaded,always]
    - *Rule:* Cleaves with a dual-edged Light-Darkness flying blade (65% Light, 35% Chaos, 25% ward bypass) inflicting 1 Blinded (3.5 s) and 2 Shadow Erosion stacks (8 s) while healing 5% max health and raising a 10% max-HP ward shield on hit. Against a Blinded foe it splits into twin eclipse arcs at 1.8x force and 45% ward bypass, and while the foe is Blinded all your Light and Darkness strikes deal 22% more damage. Landing a crit or evading an attack restores health (4% / 4.5% max HP) and linh lực (3% max) while raising a fresh eclipse ward shield (8% / 10% max HP), each once per 1 s.
  - `eclipse-mirror-reflection` (Eclipse Mirror Reflection (Nhật Nguyệt Phản Chiếu), from `item:nhat_nguyet_thuc_kinh`) — `elem/dark` tags=[light,dark,quang,am,artifact,eclipse] cd=5s cost=0.045 c_art=2.3 | Mechs: empower(1); convert=light(65%); bypass=0.2; triggers=[hit_landed,always]
    - *Rule:* Focuses the Sun-Moon Eclipse Mirror into a hybrid Light-Chaos beam (65% Light, 35% Chaos, 20% ward bypass) that inflicts 1 Blinded (3.5 s) and 1 Eroded (4 s) while granting 2 Shadow Veil stacks (8 s). Against a Blinded foe it empowers to 1.5x force with 35% ward bypass, and while the foe is Blinded all your Light and Darkness hits gain +60 resist penetration and +20% crit damage.
- **Equipped Wards:**
  - `body-vajra-shell` (Vajra Shell (Kim Cương Xác), from `body-vajra-hide-armour`) (payload=phys:140, model=cast)
- **Equipped Reserve Arts:**
  - `nhat-nguyet-thuc-quang` (Sun-Moon Eclipse Halo (Nhật Nguyệt Thực Quang), from `nhat_nguyet_thuc_kinh`, reserve=0.15) grants=[art_speed_pct +10 [light]; art_speed_pct +10 [chaos]; crit_chance_pct +6] — *Rule:* While reserved, your Light and Darkness arts fire 10% faster and your hits gain +6% crit chance.

### 4. Gear & Artifact Sets
- **Named `nhat_thuc_thien_quang_kiem`** — Eclipse Heaven-Light Blade (Nhật Thực Thiên Quang Kiếm) (G4, base `phi_kiem`, el `-`, fam `general`) [unique, holder=tu_nhat_minh(MATCH)] | Mods: artifact_attack_pct +120; artifact_power_pct +50; attack_pct +36; attack_pct +28 [light]; attack_pct +28 [am]; defense_pct +32; ward_efficiency_pct +40; resist_pct +260; khi_huyet_pct +32; crit_chance_pct +14; crit_damage_pct +55; pierce_pct +20; art_speed_pct +18; evade_pct +16; leech_health_pct +20; healing_pct +35; health_regen_pct +2; linh_luc_on_crit_pct +1.8
- **Named `nhat_nguyet_thuc_kinh`** — Sun-Moon Eclipse Mirror (Nhật Nguyệt Thực Kính) (G4, base `kinh`, el `-`, fam `general`) [unique, holder=Thiên Xu Tông's Quang+Ám Peak Nascent Soul elder(other)] | Mods: attack_pct +15 [light]; attack_pct +15 [am]; crit_damage_pct +28; crit_chance_pct +6; evade_pct +6; linh_luc_on_crit_pct +1; stack_effect_pct +18 [am, debuff]
  - *Item Effect* **Dark of the Moon**: After you evade, your next hit crits (once per pulse).
- **Named `body-vajra-hide-armour`** — Vajra-Hide Armour (Kim Cương Bì Giáp) (G4, base `giap`, el `-`, fam `body`) [holder=An elder of a body-tempering sect at Core Formation or above; otherwise Lost beneath a collapsed mountain gate(other)] | Mods: khi_huyet_pct +20; body_shield_pct +30; defense_pct +8; health_regen_inc_pct +30; block_rating +15
  - *Item Effect* **Shield Pays the Blood (Thuẫn Thế Huyết)**: Health that your arts would cost is paid from your body shield first, point for point; once the shield is gone, health pays again. Closes: your healing is 20 % weaker. | **Closes:** Your healing is 20 % weaker.
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `quang` · **Targets (10):** 7 keystones, 3 notables
  - **KEYSTONE `8994` Heaven's Eye (Thiên Nhãn)**: crit_chance_pct +25; attack_pct +37.5 [light] | Effect **Heaven's Eye (Thiên Nhãn)**: Your crits against an Exposed foe deal L5 +20 on that hit. Closes: your ward strength is 30 % lower. | **CLOSES (Downside):** ward strength -30 %
  - **KEYSTONE `9007` Nirvana (Niết Bàn)**: khi_huyet_pct +50; health_regen_pct +2.02 | Effect **Nirvana (Niết Bàn)**: Once per fight, the blow that would kill you leaves you at 30 % health instead. Closes: healing taken -30 %. | **CLOSES (Downside):** healing taken −30 % (`healing_taken_pct` −30)
  - **KEYSTONE `3726` Open Sky (Không Thiên)**: defense_pct +30; ward_efficiency_pct +20 | Effect **Open Sky (Không Thiên)**: Your wards are 5 % stronger for each extra item slot you leave empty. Closes (tree keystone): artifact power -30 %. | **CLOSES (Downside):** artifact power -30 %
  - **KEYSTONE `9002` Ageless Pine (Vạn Niên Tùng)**: health_regen_pct +2.52; khi_huyet_pct +41.6 | Effect **Ageless Pine (Vạn Niên Tùng)**: Your Wood buff stacks never fall off during a fight. Closes: Fire resistance -25. | **CLOSES (Downside):** Fire resistance −25 % (`resist_pct` [fire] −25)
  - **KEYSTONE `9005` Utmost Yang (Dương Cực)**: attack_pct +30; crit_chance_pct +20 | Effect **Utmost Yang (Dương Cực)**: Your hits deal L5 +6 for each different base element among your slotted arts, cap +30. Closes: your wards are 30 % weaker. | **CLOSES (Downside):** your wards are 30 % weaker
  - **KEYSTONE `9006` Utmost Yin (Âm Cực)**: resist_pct +750; khi_huyet_pct +33.3 | Effect **Utmost Yin (Âm Cực)**: You resist 6 more for each different base element among your slotted arts, cap +30. Closes: your hits deal 20 % less. | **CLOSES (Downside):** your hits deal 20 % less
  - **KEYSTONE `9000` Keen Edge (Lợi Phong)**: pierce_pct +25; crit_damage_pct +83.3 | Effect **Keen Edge (Lợi Phong)**: Your hits ignore the foe's block. Closes: your own block rating counts nothing. | **CLOSES (Downside):** your own block rating counts nothing
  - `notable 819` **Clear Sight (Minh Thị)**: accuracy_pct +8; attack_pct +6 [light]
  - `notable 824` **Light Veil (Quang Mạc)**: defense_pct +4; resist_pct +150 [light]
  - `notable 827` **Radiance (Quang Huy)**: attack_pct +6 [light]; crit_chance_pct +4
- **The Way:** canonical=`nhat_thuc` · facet=`Ám Nhật (Darkening Sun) / Nhật Quán (Corona Halo)` · unlocked=`nhat_thuc` · scripted=`none`
  - **Way `nhat_thuc` (Nhật Thực Đạo — Nhật Thực Thiên Quang):** Way of the Eclipse. Fuses Darkness (Ám) eclipse veils and Light (Quang) corona supernovas — blinding and eroding foes through Shadow Veil evasion before detonating amplified Solar crits. (theme_stats: `accuracy_pct, art_speed_pct, attack_pct, crit_chance_pct, crit_damage_pct, evade_pct, pierce_pct, resist_pen_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `86613.4` (Global Rank `#4`, Realm Pct `100.0%`, vs Realm Median `1.504x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`8` · mechanic_arts=`6` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, bypass, cleanse, convert, counters, debuff, effects, empower, heal, qi_restore, reserve, shield, split, statuses`
- **Synergy & Coherence:** focal=`light` (4 layers) · enabler_layers=`4` · coherence=`100.0%` (`14` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`apex`
- **Synergy Summary:** Light · 4-layer synergy · 6 mechanic arts (8 roles) · 100% coherent · 100% realm Elo
- **Next Build Level Gaps (blocking BL10):** `lv10_authored_diagram` (tactics): Hand-authored Combat Formation Diagram (cast_builds.diagram, cast_builds.gd:236) [diagram=none]

---

## #03 — Nhiếp Tẫn Sa (聶燼沙) [`nhiep_tan_sa`] · Group: `apex_lv9`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 1) · Age 510y · Sex `M` · Tier `A` · CL `7` / BL `9`
- **Name Gloss:** Embers in the sand
- **Sect / Rank / Role:** Phượng Minh Cung (chinh/great; Palace of the Phoenix's Call) | Rank: thai_thuong | Role: Grand elder; keeper of the Nest and the Ash Seat at Chúc Dung Khẩu
- **Wants:** To carry the Red Plum to Phó Ám Hương himself, tell him who burned his father, and let Phó decide what follows.
- **Secret:** The rider he burned out of the saddle at Cô Thành in 724 was Phó Thanh Mai. He still carries the red-ink note folded in his sleeve.
- **Authored Build Thesis (`build_note`):** The man at the vent: outlasts with ash rebirth and a censer that never goes out.
- **Traits:** `personality`: Honest: tam_ma_resist_pct +1.6; stealth -1.6; Patient: cultivation_speed_pct +1; travel_speed_pct -8; Stubborn: status_resist_pct +6; escape_pct -2.4 | `calling`: Teacher: healing_pct +2.4; cultivation_speed_pct -0.5 | `gained`: Battle-hardened: status_resist_pct +3; healing_taken_pct -2.4; trigger: war_victory | `upbringing`: Merchant's child: Raised behind a counter; counts in their sleep. (mission_income_pct +8) | `talent`: Dao-hearted (T3): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +20; tam_ma_resist_pct +12) | `path`: Fire-tempered: Fire runs hot in them: quick temper, quick pulse, quick hand. (attack_pct +5 [fire]; art_speed_pct +3); Long-secluded: Spent decades in closed-door cultivation; deep, out of date, awkward. (cultivation_speed_pct +4; mi_luc -4) | `health`: Old wound: A wound that never closed properly; aches before rain. (khi_huyet_pct -4)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** hoa:86, tho:32, moc:20 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:70, can_cot:72, than_hon:76, khi_van:50, dao_tam:86, mi_luc:44
- **Skills:** dan_dao:4, tran_phap:5

### 3. Techniques & Unlocked Combat Arts
- **MAIN `five-virtue-phoenix-canon`** — Five-Virtue Phoenix Canon (Ngũ Đức Phượng Hoàng Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: linh_luc_pct +14; tam_ma_resist_pct +10; attack_pct +8 [hoa]; damage_more +3 [hoa]; stack_effect_pct +12 [hoa, debuff]; healing_pct +8; linh_luc_regen_inc_pct +6 | Unlocks: `furnace-heart, five-colour-plumage, phoenix-sings-high-ridge, perch-on-the-wutong`
  - *Tech Effect* **Birds Pay Court to the Phoenix**: Five-Virtue Phoenix Canon (passive art, layer 5, authored d36): Each hit your bird companions land lays on you the next Five-Colour Plumage colour you lack, at most once a pulse. Each time you spend a full plumage (five colours), you heal 3 % of your maximum health and your companions' next hits deal 30 % more.
- **AUX_1 `ashen-phoenix-canon`** — Ashen Phoenix Canon (Hôi Phượng Điển) (Tier 2, Layer 12/12) | Passives/Bonuses: khi_huyet_pct +10; tam_ma_resist_pct +8; damage_more +4 [over_time, hoa]; attack_pct +8 [over_time, hoa]; healing_pct +10; leech_health_pct +10; stack_effect_pct +10; status_duration_pct +10 [curse] | Unlocks: `blood-fed-pyre, heat-haze, ash-rebirth`
- **AUX_2 `morning-sun-feather-fan`** — Morning Sun Feather Fan (Triêu Dương Vũ Phiến Quyết) (Tier 1, Layer 9/9) | Passives/Bonuses: attack_pct +8; attack_pct +6 [hoa]; art_speed_pct +10 [hoa]; crit_chance_pct +4 [hoa]; stack_duration_pct +10 [hoa, debuff]; evade_pct +2 | Unlocks: `flint-volley, hundred-plumes, wing-screen`
- **Unlocked Combat Arts (10 total):**
  - `furnace-heart` (Furnace Heart (Lô Tâm Tích Nhiệt), from `tech:five-virtue-phoenix-canon`) — `elem/fire` tags=[fire,seal,heat] cd=4s cost=0.04 c_art=1.5 | Mechs: steps(1); counters=[heat]; triggers=[hit_landed,art_fired,always]
    - *Rule:* Every Fire hit you land builds 1 Heat and this art builds 3 (no cap; Heat fades slowly), and each Heat adds 1 % more Fire damage. When you have 4 Heat and either the foe has 15 Burn stacks or you fired two arts of the Red Sun Scripture within 3 s, this art vents: it hits two and a half times as hard, burns off up to 60 Burn stacks as Fire free hits (each stack burnt is one more free hit, no cap) and spends 4 Heat.
  - `five-colour-plumage` (Five-Colour Plumage (Ngũ Thải Vũ), from `tech:five-virtue-phoenix-canon`) — `elem/fire` tags=[fire,plumage] cd=4s cost=0.04 c_art=1.4 | Mechs: buff=2stk/6s; counters=[plumage,pl_c1,pl_c2,pl_c3,pl_c4,pl_c5,pl_added,pl_repeat,pl_repeat_wait,pl_armed,pl_active,pl_spent_flag,pl_bird_flag,pl_small_flag,pl_virtue_flag]; triggers=[art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,always,always,hit_landed,hit_landed]
    - *Rule:* A Fire hit laying 2 Fire buffs. Each art lays the plumage colour of its kind: Fire canon art, fan art, song art, heal or Wood art, ward. Two Fire arts that add no new colour lay 1 repeat colour. At five colours the plumage is spent: your next art deals L5 +20 more and heals 30 % of its damage (L5 +10 and 15 % if any colour was a repeat).
  - `phoenix-sings-high-ridge` (The Phoenix Sings on the High Ridge (Minh Ư Cao Cương), from `tech:five-virtue-phoenix-canon`) — `elem/fire` tags=[fire,song] cd=6s cost=0.05 c_art=1.8 | Mechs: debuff=2stk/6s; counters=[plumage]; triggers=[always,art_fired]
    - *Rule:* A sung burst of Fire around the holder laying 2 Burn stacks; deals 8 % more damage, lays 1 extra Burn stack, and restores 1 % linh lực for each Plumage colour currently held.
  - `perch-on-the-wutong` (Perch on the Wutong (Thê Ngô Đồng), from `tech:five-virtue-phoenix-canon`) — `elem/wood` tags=[wood,ward] cd=6s cost=0.04 c_art=0 | Mechs: buff=2stk/6s; states=[wutong-perch]; counters=[perch_bark]; triggers=[art_fired,pulse,art_fired]
    - *Rule:* Sets a still wutong field and raises a bark ward (4 % of max health). Each Composed second inside it grows the bark ward by another 4 %; the first Fire art after bark is gathered consumes the ward and releases it as Fire damage while the wutong field remains standing.
  - `blood-fed-pyre` (Blood-Fed Pyre (Huyết Dưỡng Hỏa), from `tech:ashen-phoenix-canon`) — `elem/fire` tags=[fire,heavy,pyre] cd=4s cost=0.02 c_art=2.2 | Mechs: hp_cost=0.05; triggers=[always,hit_landed]
    - *Rule:* Costs 5 % of your health besides a little linh lực. It deals 8 % more for every 10 % of health you are missing and returns 15 % of its damage as health.
  - `heat-haze` (Heat Haze (Nhiệt Phù Chướng), from `tech:ashen-phoenix-canon`) — `elem/fire` tags=[fire,seal,haze] cd=7s cost=0.04 c_art=1.4 | Mechs: debuff=3stk/6s; steps(1); statuses=[slowed_time(3s)]; triggers=[tick_dealt]
    - *Rule:* A Fire hit that lays 3 Burn stacks for 6 s and 1 Slowed Time. While the foe carries 25 Burn stacks or more, each Burn tick adds another Slowed Time (at most once a pulse). With 25 Burn on the foe, or a foe low on linh lực, or 2 Slowed Time on it, or another Ashen Phoenix art fired in the last 3 s, it becomes a Stifling Heat: three and a half times the hit, 2 more Slowed Time, and up to 25 Burn stacks are burnt off to delay everything the foe has.
  - `ash-rebirth` (Ash Rebirth (Tro Tàn Tái Sinh), from `tech:ashen-phoenix-canon`) — `elem/fire` tags=[fire,seal,ash] cd=5s cost=0.04 c_art=1.5 | Mechs: debuff=3stk/6s; steps(1); counters=[ash]; triggers=[tick_dealt,down,refused,step_unlocked]
    - *Rule:* A Fire hit that lays 3 Burn stacks. Every Burn tick you deal gathers Ash (no cap); once per fight, with 3 Ash or more, you refuse to go Down and rise healed for 3 % of your health per Ash. With 6 Ash or below 35 % health, and either 20 Burn on the foe or two Ashen Phoenix arts in 3 s, it becomes a Phoenix Pyre: five times the hit, 8 Burn stacks and a 10 % heal, spending 6 Ash.
  - `flint-volley` (Flint Volley (Đả Thạch Liên Hỏa), from `tech:morning-sun-feather-fan`) — `elem/fire` tags=[fire,palm,quick] cd=9s cost=0.03 c_art=1 | Mechs: debuff=2stk/6s; steps(1); charges=3; triggers=[art_fired]
    - *Rule:* Holds 3 charges: each firing is a Fire hit that lays 2 Burn stacks for 6 s, and a spent charge refires after the minimum cooldown. Every quick Fire art you fire quickens all your arts by 4 % for 3 s, stacking. With 6 Fire buff stacks or 15 Burn on the foe, and another Red Sun art fired in the last 3 s, the firing becomes a Flashfire: four hits at nine tenths strength, spending up to 6 of your Fire buff stacks.
  - `hundred-plumes` (Hundred Plumes (Bách Vũ), from `tech:morning-sun-feather-fan`) — `elem/fire` tags=[fire,fan,feather,split] cd=4.5s cost=0.04 c_art=1.5 | Mechs: empower(1); split=[0.25, 0.25, 0.25, 0.25]; triggers=[hit_landed]
    - *Rule:* A sweep throwing 4 burning feathers; each feather that lands lays 1 Burn stack for 6 s. Against a foe carrying 5 or more Burn stacks, it throws 6 feathers instead.
  - `wing-screen` (Wing Screen (Dực Bình), from `tech:morning-sun-feather-fan`) — `elem/fire` tags=[fire,fan,ward] cd=5s cost=0.03 c_art=0 | Mechs: counters=[wing_guard]; triggers=[art_fired,always,was_hit]
    - *Rule:* The fan opened as a screen: raises a small ward and cuts the next hit taken by 25 %, laying 1 Burn stack for 6 s on the attacker.

### 4. Gear & Artifact Sets
- **Named `pm-ash-seat-censer`** — Censer of the Ash Seat (Niết Tọa Hương Lô) (G4, base `huong_lo`, el `hoa`, fam `fire`) [unique, holder=nhiep_tan_sa(MATCH)] | Mods: stack_grant +1 [hoa, buff]; stack_duration_pct +30 [hoa, debuff]; healing_pct +14; soul_res_pct +16; linh_luc_regen_inc_pct +14
  - *Item Effect* **Sit Beside**: Ash-Seat Censer (pm-ash-seat-censer): A member of the holder's sect who attempts a breakthrough beside the lit censer has heart-demon odds cut by a quarter, and a failed attempt leaves no meridian scar.
- **Named `pm-vent-ash-robe`** — Robe of the Vent Ash (Hỏa Khẩu Tro Bào) (G4, base `dao_bao`, el `hoa`, fam `fire`) [unique, holder=nhiep_tan_sa(MATCH)] | Mods: khi_huyet_pct +14; resist_pct +150 [fire]; health_regen_inc_pct +30; defense_pct +8
- **Named `pm-siege-line-fan`** — Fan of the Siege Line (Vi Thành Phiến) (G4, base `phien`, el `hoa`, fam `fire`) [unique, holder=nhiep_tan_sa(MATCH)] | Mods: attack_pct +20 [fire]; stack_duration_pct +30 [hoa, debuff]; art_speed_pct +10 [fire]; linh_luc_regen_inc_pct +12
- **Artifact Sets (Active & Partial):**
  - **The Ash Seat (Tro Tọa Tam Bảo)** (`pm-ash-seat`, 3/3 — COMPLETE) | Equipped: `pm-ash-seat-censer, pm-vent-ash-robe, pm-siege-line-fan`
    - *Unlocked (2pc):* health_regen_inc_pct +15; stack_duration_pct +15 [hoa, debuff]
    - *Unlocked (3pc):* none | Effect **The Censer Remembers (Lô Ức)**: The Ash Seat, full set (3 pieces): each second a foe burns under your Fire, the censer banks 0.5 % of your health, and the bank leaks 2 % of itself each second you deal no Fire. When you rise from the ash, the bank returns as a ward. With no rebirth left, you may spend the bank once a fight as a heal when you fall below a quarter of your health.
    - *Set Story:* The fan from the siege of 724, the censer lit in 952 and the robe that has lain in the vent's ash since. The grand elder has held all three for two hundred years, and the palace's breakthroughs happen beside them.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `hoa` · **Targets (9):** 1 keystones, 8 notables
  - **KEYSTONE `9007` Nirvana (Niết Bàn)**: khi_huyet_pct +50; health_regen_pct +2.02 | Effect **Nirvana (Niết Bàn)**: Once per fight, the blow that would kill you leaves you at 30 % health instead. Closes: healing taken -30 %. | **CLOSES (Downside):** healing taken −30 % (`healing_taken_pct` −30)
  - `notable 2493` **Phoenix Nest (Phượng Sào)**: health_regen_pct +0.4; healing_taken_pct +8
  - `notable 2463` **Phoenix Down (Phượng Nhung)**: khi_huyet_pct +6.6; healing_taken_pct +8
  - `notable 2601` **Dry Kindling (Can Sài)**: attack_pct +6 [moc]; attack_pct +6 [hoa]
  - `notable 2471` **Rise From Ash (Dục Hỏa)**: health_regen_pct +0.5; health_regen_inc_pct +10
  - `notable 2639` **Long Burn (Cửu Thiêu)**: stack_duration_pct +20 [hoa, debuff]; stack_effect_pct +16 [hoa, debuff]
  - `notable 2642` **Prairie Fire (Liệu Nguyên Hỏa)**: stack_effect_pct +16 [hoa, debuff]; attack_pct +8 [over_time, hoa] | Effect **Wildfire (Dã Hỏa)**: When one of your Burn batches runs out, half its stacks rekindle as a new batch for 2 pulses, once per batch.
  - `notable 2934` **Rebirth Flame (Niết Bàn Hỏa)**: healing_pct +8; health_regen_pct +0.4
  - `notable 2936` **Undying Ember (Bất Diệt Hỏa)**: khi_huyet_pct +6.6; healing_taken_pct +8
- **The Way:** canonical=`hoa` · facet=`Tro Tàn (Ash: After the Burn)` · unlocked=`hoa` · scripted=`none`
  - **Way `hoa` (Hỏa Đạo — Phần Thiên):** Fire — Burning Heaven. Unbounded Burn stacks, Lava conversion, Pill Fire alchemy, Ash bursts, and Phoenix rebirth. (theme_stats: `alchemy_success, attack_pct, block_rating, crit_damage_pct, dan_doc_resist_pct, evade_pct, healing_pct, health_regen_pct, khi_huyet_pct, pill_effect_pct, resist_pct, resist_pen_pct, stack_duration_pct, stack_effect_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `65860.8` (Global Rank `#9`, Realm Pct `87.5%`, vs Realm Median `1.144x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`10` · mechanic_arts=`10` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, charges, counters, debuff, effects, empower, heal, hp_cost, qi_restore, split, states, statuses, steps`
- **Synergy & Coherence:** focal=`fire` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`22` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`apex`
- **Synergy Summary:** Fire · 5-layer synergy · 10 mechanic arts (8 roles) · 100% coherent · 88% realm Elo
- **Next Build Level Gaps (blocking BL10):** `lv10_authored_diagram` (tactics): Hand-authored Combat Formation Diagram (cast_builds.diagram, cast_builds.gd:236) [diagram=none]

---

## #04 — Sử Hoành Dực (史橫翼) [`su_hoanh_duc`] · Group: `apex_lv9`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 0) · Age 265y · Sex `M` · Tier `A` · CL `7` / BL `9`
- **Name Gloss:** Wings spread wide (the phoenix's wing-mark is righteousness)
- **Sect / Rank / Role:** Phượng Minh Cung (chinh/great; Palace of the Phoenix's Call) | Rank: truong_lao | Role: War elder; master of the Hall of Righteousness (Nghĩa Đường)
- **Wants:** Cố Dạ Lan dead and the right wing back beside the left; failing that, war with Thính Vũ while he can still lead it.
- **Secret:** In council in 1090 he spoke for keeping Băng Tâm's red sword hidden. He knows the palace holds it the way the Tower holds his wife's fan, and cannot stand to hear it said.
- **Authored Build Thesis (`build_note`):** One wing: throws a hundred burning feathers and finishes with the crit the pair was built for.
- **Traits:** `personality`: Vengeful: escape_pct +2.4; tam_ma_resist_pct -1.6; Loyal: mission_income_pct +3.4; escape_pct -2.4; Warlike: status_resist_pct +6; cultivation_speed_pct -1 | `calling`: Strategist: escape_pct +1.2; cultivation_speed_pct -0.5 | `gained`: Battle-hardened: status_resist_pct +3; healing_taken_pct -2.4; trigger: war_victory | `upbringing`: Sect-raised: Taken in as a child; the sect is the only home they know. (cultivation_speed_pct +3) | `talent`: Robust (T2): Bone and body (căn cốt) gift. (can_cot +12; khi_huyet_pct +4) | `path`: Fire-tempered: Fire runs hot in them: quick temper, quick pulse, quick hand. (attack_pct +5 [fire]; art_speed_pct +3); Lightning-scarred: Survived a lightning strike or a failed tribulation wave; it still hums in them. (attack_pct +5 [lightning]; status_resist_pct +4) | `coping`: Vow of vengeance: Copes by living for one revenge. (attack_pct +3)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** hoa:84, kim:38 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:66, can_cot:80, than_hon:64, khi_van:58, dao_tam:72, mi_luc:60
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `five-virtue-phoenix-canon`** — Five-Virtue Phoenix Canon (Ngũ Đức Phượng Hoàng Kinh) (Tier 2, Layer 11/12) | Passives/Bonuses: linh_luc_pct +14; tam_ma_resist_pct +10; attack_pct +8 [hoa]; damage_more +3 [hoa]; stack_effect_pct +12 [hoa, debuff]; healing_pct +8; linh_luc_regen_inc_pct +6 | Unlocks: `furnace-heart, five-colour-plumage, phoenix-sings-high-ridge, perch-on-the-wutong`
  - *Tech Effect* **Birds Pay Court to the Phoenix**: Five-Virtue Phoenix Canon (passive art, layer 5, authored d36): Each hit your bird companions land lays on you the next Five-Colour Plumage colour you lack, at most once a pulse. Each time you spend a full plumage (five colours), you heal 3 % of your maximum health and your companions' next hits deal 30 % more.
- **AUX_1 `morning-sun-feather-fan`** — Morning Sun Feather Fan (Triêu Dương Vũ Phiến Quyết) (Tier 1, Layer 9/9) | Passives/Bonuses: attack_pct +8; attack_pct +6 [hoa]; art_speed_pct +10 [hoa]; crit_chance_pct +4 [hoa]; stack_duration_pct +10 [hoa, debuff]; evade_pct +2 | Unlocks: `flint-volley, hundred-plumes, wing-screen`
- **AUX_2 `ashen-phoenix-canon`** — Ashen Phoenix Canon (Hôi Phượng Điển) (Tier 2, Layer 9/12) | Passives/Bonuses: khi_huyet_pct +10; tam_ma_resist_pct +8; damage_more +4 [over_time, hoa]; attack_pct +8 [over_time, hoa]; healing_pct +10; leech_health_pct +10; stack_effect_pct +10; status_duration_pct +10 [curse] | Unlocks: `blood-fed-pyre, heat-haze, ash-rebirth`
- **Unlocked Combat Arts (10 total):**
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
  - `blood-fed-pyre` (Blood-Fed Pyre (Huyết Dưỡng Hỏa), from `tech:ashen-phoenix-canon`) — `elem/fire` tags=[fire,heavy,pyre] cd=4s cost=0.02 c_art=2.2 | Mechs: hp_cost=0.05; triggers=[always,hit_landed]
    - *Rule:* Costs 5 % of your health besides a little linh lực. It deals 8 % more for every 10 % of health you are missing and returns 15 % of its damage as health.
  - `heat-haze` (Heat Haze (Nhiệt Phù Chướng), from `tech:ashen-phoenix-canon`) — `elem/fire` tags=[fire,seal,haze] cd=7s cost=0.04 c_art=1.4 | Mechs: debuff=3stk/6s; steps(1); statuses=[slowed_time(3s)]; triggers=[tick_dealt]
    - *Rule:* A Fire hit that lays 3 Burn stacks for 6 s and 1 Slowed Time. While the foe carries 25 Burn stacks or more, each Burn tick adds another Slowed Time (at most once a pulse). With 25 Burn on the foe, or a foe low on linh lực, or 2 Slowed Time on it, or another Ashen Phoenix art fired in the last 3 s, it becomes a Stifling Heat: three and a half times the hit, 2 more Slowed Time, and up to 25 Burn stacks are burnt off to delay everything the foe has.
  - `ash-rebirth` (Ash Rebirth (Tro Tàn Tái Sinh), from `tech:ashen-phoenix-canon`) — `elem/fire` tags=[fire,seal,ash] cd=5s cost=0.04 c_art=1.5 | Mechs: debuff=3stk/6s; steps(1); counters=[ash]; triggers=[tick_dealt,down,refused,step_unlocked]
    - *Rule:* A Fire hit that lays 3 Burn stacks. Every Burn tick you deal gathers Ash (no cap); once per fight, with 3 Ash or more, you refuse to go Down and rise healed for 3 % of your health per Ash. With 6 Ash or below 35 % health, and either 20 Burn on the foe or two Ashen Phoenix arts in 3 s, it becomes a Phoenix Pyre: five times the hit, 8 Burn stacks and a 10 % heal, spending 6 Ash.

### 4. Gear & Artifact Sets
- **Named `pm-left-wing-fan`** — Left Wing (Tả Dực Phiến) (G4, base `phien`, el `hoa`, fam `fire`) [unique, holder=su_hoanh_duc(MATCH)] | Mods: attack_pct +20 [fire]; crit_chance_pct +6; art_speed_pct +10 [fire]; stack_duration_pct +24 [hoa, debuff]
- **Named `pm-righteous-hall-mail`** — Mail of the Hall of Righteousness (Nghĩa Đường Giáp) (G4, base `giap`, el `hoa`, fam `fire`) [unique, holder=su_hoanh_duc(MATCH)] | Mods: defense_pct +10; khi_huyet_pct +14; resist_pct +150 [fire]; status_resist_pct +10
- **Named `pm-dan-huynh-pendant`** — Pendant of Dụ Đan Huỳnh (Đan Huỳnh Ngọc Bội) (G4, base `ngoc_boi`, el `hoa`, fam `fire`) [unique, holder=su_hoanh_duc(MATCH)] | Mods: crit_damage_pct +30; pierce_pct +8; attack_pct +16 [fire]; than_thuc_pct +4
- **Artifact Sets (Active & Partial):**
  - **The Hall Stands (Nghĩa Đường Song Bảo)** (`pm-hall-stands`, 2/2 — COMPLETE) | Equipped: `pm-righteous-hall-mail, pm-dan-huynh-pendant`
    - *Unlocked (2pc):* crit_chance_pct +4; attack_pct +8 [fire] | Effect **Burning Feathers (Hỏa Vũ)**: The Hall Stands, full set (2 pieces): each fan crit lays one more Burn batch. Against a foe who carries ten or more of your Burn batches, your Fire crit chance rises by 10 %.
    - *Set Story:* What Sử Hoành Dực carries in place of the fan that was taken: the mail he had made after the pass and her pendant. He wears them beside the left wing, and the Twin Wings stay parted until the Tower gives the right one back.
  - **Twin Wings (Song Dực Phiến)** (`pm-twin-wings`, 1/2 — PARTIAL) | Equipped: `pm-left-wing-fan` | Missing: `pm-right-wing-fan`
    - *Locked (2pc):* crit_chance_pct +6; attack_pct +8 [fire] | Effect **Two Wings Beat (Song Dực Phấn)**
    - *Set Story:* Made for Sử Hoành Dực and Dụ Đan Huỳnh in 1100; parted at Đan Sơn Mạch in 1154.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `hoa` · **Targets (7):** 1 keystones, 6 notables
  - **KEYSTONE `9008` Fire Lotus (Hỏa Liên)**: crit_chance_pct +37.5 [hoa]; stack_effect_pct +100 [hoa, debuff] | Effect **Fire Lotus (Hỏa Liên)**: Your crits apply two more Burn stacks. Closes: crit damage -30 %. | **CLOSES (Downside):** crit damage −30 % (`crit_damage_pct` −30)
  - `notable 2493` **Phoenix Nest (Phượng Sào)**: health_regen_pct +0.4; healing_taken_pct +8
  - `notable 2463` **Phoenix Down (Phượng Nhung)**: khi_huyet_pct +6.6; healing_taken_pct +8
  - `notable 2504` **Golden Feathers (Kim Vũ)**: attack_pct +6 [hoa]; crit_chance_pct +6 [hoa]
  - `notable 2506` **Crow Over the Sun (Kim Ô Việt Nhật)**: art_speed_pct +10 [hoa]; crit_damage_pct +20 [hoa]
  - `notable 2203` **True Flame (Chân Hỏa)**: attack_pct +6 [fire]; resist_pen_pct +60 [fire]
  - `notable 2205` **Sun Disc (Thái Dương Luân)**: crit_chance_pct +6 [fire]; crit_damage_pct +20 [hoa]
- **The Way:** canonical=`han` · facet=`Kẻ Thù (the Nemesis) / Huyết Thệ (Blood Oath)` · unlocked=`han` · scripted=`none`
  - **Way `han` (Hận Đạo — Hận Hải Nan Điền):** Hatred — a Sea of Hatred No One Can Fill. Sworn Nemesis hunts, World Database grudge lists, retaliatory Vengeance scaling, deadly Blood Oaths, and heart-demon fueled qi. (theme_stats: `attack_pct, crit_damage_pct, dao_tam, khi_huyet_pct, linh_luc_regen_pct, pierce_pct, status_resist_pct, tam_ma_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `62654.3` (Global Rank `#16`, Realm Pct `72.5%`, vs Realm Median `1.088x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`10` · mechanic_arts=`10` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, charges, counters, debuff, effects, empower, heal, hp_cost, qi_restore, split, states, statuses, steps`
- **Synergy & Coherence:** focal=`fire` (5 layers) · enabler_layers=`4` · coherence=`100.0%` (`25` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`apex`
- **Synergy Summary:** Fire · 5-layer synergy · 10 mechanic arts (8 roles) · 100% coherent · 72% realm Elo
- **Next Build Level Gaps (blocking BL10):** `lv10_authored_diagram` (tactics): Hand-authored Combat Formation Diagram (cast_builds.diagram, cast_builds.gd:236) [diagram=none]

---

## #05 — Đàm Tùng Lại (譚松籟) [`dam_tung_lai`] · Group: `apex_lv9`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 2) · Age 680y · Sex `M` · Tier `A` · CL `8` / BL `9`
- **Name Gloss:** Tùng lại is the sound of wind in pines
- **Sect / Rank / Role:** Tùng Đào Cung (chinh/great; Palace of the Pine Waves) | Rank: tong_chu | Role: Head of Tùng Đào Cung since 900; the head who lost the Cold Ford and goes to war only for his vassals
- **Wants:** To leave a sect that shelters what grows under it rather than one that spreads, and to see Vi Thanh Âm, whom he named heir in 1199, come through the Root Hall's searches whole.
- **Secret:** He answers none of Ngu's letters because he wrote one in 906, a long one, and the Coiled Root Hall's men took it before it left the palace. It has passed from master to master of that hall, and Nhiếp Cô Tân has held it since 1090. In it Đàm wrote that the Cold Ford was never Tùng Đào's to keep.
- **Authored Build Thesis (`build_note`):** A calm teacher who answers force with patience: wave heals, his master's canon, a palm that only answers.
- **Traits:** `personality`: Calm: qi_deviation_pct -2.4; status_resist_pct -6; Humble: tam_ma_resist_pct +1.6; mi_luc -2.4; Generous: mi_luc +2.4; mission_income_pct -3.4 | `calling`: Teacher: healing_pct +2.4; cultivation_speed_pct -0.5 | `gained`: Humbled: tam_ma_resist_pct +0.8; mission_income_pct -1.7; trigger: defeated_by_lesser | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Deep (T2): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +12; soul_res_pct +6); Unshaken (T2): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +12; tam_ma_resist_pct +6) | `path`: Flawless foundation: Built every stage without a crack; slow and sure. (breakthrough_chance +3; linh_luc_pct +4) | `lifestyle`: Born teacher: Cannot see talent without wanting to shape it. (cultivation_speed_pct +1)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** moc:85, thuy:72 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:82, can_cot:60, than_hon:72, khi_van:58, dao_tam:86, mi_luc:72
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `pine-wave-true-canon`** — Pine Wave True Canon (Tùng Đào Chân Kinh) (Tier 3, Layer 13/15) | Passives/Bonuses: linh_luc_pct +16; khi_huyet_pct +12; lifespan_years +12; healing_pct +10; attack_pct +10 [moc]; attack_pct +8 [thuy]; stack_duration_pct +16 [moc, buff]; linh_luc_regen_inc_pct +12 | Unlocks: `second-spring, rooted-form, gathering-wave, ten-thousand-pines-answer, the-wave-comes-back`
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
- **Named `td-pine-wave-seal`** — Seal of the Pine Waves (Tùng Đào Ấn) (G4, base `an`, el `moc`, fam `wood`) [unique, holder=dam_tung_lai(MATCH)] | Mods: attack_pct +22 [moc]; art_speed_pct +10 [moc]; linh_luc_pct +12; stack_effect_pct +16 [moc, buff]; khi_huyet_pct +8
- **Named `td-listening-robe`** — Robe of the Listening Dawn (Thính Hiểu Bào) (G4, base `dao_bao`, el `moc`, fam `wood`) [unique, holder=dam_tung_lai(MATCH)] | Mods: defense_pct +12; healing_taken_pct +12; linh_luc_regen_inc_pct +20; soul_res_pct +8; khi_huyet_pct +10
  - *Item Effect* **Hear It Coming**: Robe of the Listening Dawn: the first art each fight that would stun or root you is heard before it lands, and fails.
- **Named `td-pine-heart-censer`** — Pine-Heart Censer (Tùng Tâm Lô) (G4, base `huong_lo`, el `moc`, fam `wood`) [unique, holder=dam_tung_lai(MATCH)] | Mods: healing_pct +12; stack_duration_pct +30 [moc, buff]; than_thuc_pct +6; linh_luc_pct +8; cultivation_speed_pct +12
  - *Item Effect* **One Stick of Listening**: Pine-Heart Censer: out of combat, disciples who sit in its smoke for the listening cultivate 10 % faster that season.
- **Artifact Sets (Active & Partial):**
  - **Pine Waves Regalia (Tùng Đào Tam Bảo)** (`td-pine-regalia`, 3/3 — COMPLETE) | Equipped: `td-pine-wave-seal, td-listening-robe, td-pine-heart-censer`
    - *Unlocked (2pc):* healing_pct +8; linh_luc_pct +6
    - *Unlocked (3pc):* none | Effect **The Sea Answers**: Pine Waves Regalia, full set: while you stay Composed, every 3 s a wave goes out from you (wave 1 heals 2 % health and lays 1 Wood stack; each wave after adds +0.4 % heal and +1 Wood stack, uncapped); every wave after the fifth costs 2 % of your maximum linh lực, and waves break if you stop being Composed or cannot pay.
    - *Set Story:* Kỳ Tùng Ẩn made all three in the palace's first thirty years. Unlike the regalia of Băng Tâm and Thúy Vi, Tùng Đào's has never been split: Thôi Khinh Hồng handed all three to Đàm Tùng Lại in one morning in 900. The Coiled Root Hall says a head who gave up the Cold Ford should not wear them, and Đàm, who agrees more than he says, wears only the robe except at the new year.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `moc` · **Targets (8):** 2 keystones, 6 notables
  - **KEYSTONE `6619` Sun and Rain (Nhật Vũ)**: health_regen_inc_pct +83.3; linh_luc_regen_inc_pct +31.2 | Effect **Sun and Rain (Nhật Vũ)**: Your health regeneration also restores linh lực, at half the amount (as a share of each pool). Closes: maximum linh lực -30 %. | **CLOSES (Downside):** maximum linh lực -30 %
  - **KEYSTONE `9013` Water Begets Wood (Thủy Sinh Mộc)**: health_regen_pct +2.52; linh_luc_pct +25 | Effect **Water Begets Wood (Thủy Sinh Mộc)**: Your Water buff stacks also count as Wood buff stacks. Closes: Earth arts you slot deal 50 % less. | **CLOSES (Downside):** arts of Earth (Thổ) you slot deal 50 % less
  - `notable 6169` **Pine Bark (Tùng Bì)**: can_cot +1.33; status_resist_pct +20 [poison]
  - `notable 6166` **Pine Strength (Tùng Lực)**: can_cot +1.66; khi_huyet_pct +5
  - `notable 6170` **Pine Needle Tea (Tùng Châm Trà)**: status_resist_pct +20 [poison]; health_regen_inc_pct +13.3
  - `notable 6300` **Spring Shoots (Xuân Duẩn)**: health_regen_pct +0.4; cultivation_speed_pct +1.8
  - `notable 6100` **Spring Rain (Xuân Vũ)**: cultivation_speed_pct +1.8; health_regen_inc_pct +13.3
  - `notable 5000` **Dao in Dreams (Mộng Trung Ngộ Đạo)**: cultivation_speed_pct +0.9
- **The Way:** canonical=`su` · facet=`Giảng Đạo (Teaching) / Đạo Thống (Lineage)` · unlocked=`su` · scripted=`none`
  - **Way `su` (Sư Đạo — Truyền Đăng):** Teaching — Passing the Lamp. NPC pupils in the world, comprehension through teaching, lineage-boosted arts, breakthrough mentoring, and lasting legacy. (theme_stats: `attack_pct, dao_tam, khi_huyet_pct, mission_income_pct, ngo_tinh, tam_ma_resist_pct, than_thuc_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `62449.1` (Global Rank `#17`, Realm Pct `70.0%`, vs Realm Median `1.084x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`8` · mechanic_arts=`8` · roles=`companion_summon, counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, charges, counters, debuff, effects, empower, guards, heal, qi_restore, states, steps, summon`
- **Synergy & Coherence:** focal=`wood` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`12` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`apex`
- **Synergy Summary:** Wood · 5-layer synergy · 8 mechanic arts (8 roles) · 100% coherent · 70% realm Elo
- **Next Build Level Gaps (blocking BL10):** `lv10_authored_diagram` (tactics): Hand-authored Combat Formation Diagram (cast_builds.diagram, cast_builds.gd:236) [diagram=none]

---

## #06 — Đoạn Thương Hải (段滄海) [`doan_thuong_hai`] · Group: `apex_lv9`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 1) · Age 480y · Sex `M` · Tier `A` · CL `8` / BL `9`
- **Name Gloss:** Broken on the blue sea
- **Sect / Rank / Role:** Unaffiliated / Rogue | Rank: - | Role: The only man to survive a Hóa Thần tribulation that killed his master (age 480); blind since, lives by the pool of Đàm Ảnh Thành
- **Wants:** To hear the sail again, and to learn whether his master was right about where the fleet went.
- **Secret:** He knows how he lived: the mirror drank the strike meant for him, and he has guessed that something drank Mạc Quy Khư's. He has told no one, because every Nguyên Anh on the continent would come for the mirror. He also knows that Diệp Tố Quyên did paint the morning of 705 for him in 1062. He heard the paper burn, and he let her tell him it had failed.
- **Authored Build Thesis (`build_note`):** The blind survivor of a Hóa Thần tribulation: a still lake that hears every move and answers it, scarred against lightning, with a mirror that takes the bolt.
- **Traits:** `personality`: Calm: qi_deviation_pct -2.4; status_resist_pct -6; Patient: cultivation_speed_pct +1; travel_speed_pct -8; Reclusive: stealth +1.6; travel_speed_pct -8 | `calling`: Wanderer: travel_speed_pct +4; mission_income_pct -1.7 | `gained`: Grieving: cultivation_speed_pct -3.6; trigger: bereaved | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Vast-souled (T3): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +20; soul_res_pct +12; than_thuc_pct +6); Fate-touched (T3): Fortune (khí vận) gift; tier 3 overlaps v1 Heaven-favoured and replaces it for new records. (khi_van +20; co_duyen_pct +14) | `path`: Tribulation survivor: Faced heaven's lightning and lived (crossing a great gate or surviving a failed wave). (khi_huyet_pct +4; status_resist_pct +4); Lightning-scarred: Survived a lightning strike or a failed tribulation wave; it still hums in them. (attack_pct +5 [lightning]; status_resist_pct +4) | `lifestyle`: Tea master: Keeps a tea ritual; spirit teas calm the mind. (tam_ma_resist_pct +3) | `health`: Blind: Sightless; divine sense sees for them. (accuracy_pct -4; than_thuc_pct +6)

### 2. Stats & Foundation
- **Archetype:** `tan_tu` · **Root Elements:** thuy:86, hoa:44, kim:48 · **Variant Roots:** loi:56
- **Thiên Phú (6 stats):** ngo_tinh:80, can_cot:66, than_hon:90, khi_van:86, dao_tam:86, mi_luc:46
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `still-moon-tide-scripture`** — Still Moon Tide Scripture (Tĩnh Nguyệt Triều Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: linh_luc_pct +12; khi_huyet_pct +10; art_speed_pct +12 [thuy]; healing_pct +14; health_regen_inc_pct +18; stack_duration_pct +10; linh_luc_regen_inc_pct +3 | Unlocks: `deep-lake-stance, gathering-wave, brimming-cup, swelling-tide-palm`
- **AUX_1 `hundred-echo-palm-scripture`** — Hundred Echo Palm Scripture (Bách Hưởng Chưởng Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: linh_luc_pct +10; crit_chance_pct +4 [palm]; art_speed_pct +8 [palm]; crit_damage_pct +20 [palm]; attack_pct +6 [palm]; art_cost_pct -3 [physical] | Unlocks: `answering-palm, twin-shadow-fist, rolling-barrage-fist`
- **Unlocked Combat Arts (7 total):**
  - `deep-lake-stance` (Deep Lake Stance (Thâm Hồ Thế), from `tech:still-moon-tide-scripture`) — `elem/water` tags=[water,stance,form] cd=3s cost=0.03 c_art=0 | Mechs: empower(1); states=[deep-lake]; counters=[tide]; triggers=[art_fired,pulse]
    - *Rule:* Firing it enters or leaves the Deep Lake: inside you regenerate and heal faster, gain a Water stack and a Tide every pulse, and deal 30 % less damage. Leaving the lake with 6 Water stacks, 4 Tide or half health or less lets it flow out: one big hit, a free hit per Water stack spent, and a 5 % heal.
  - `gathering-wave` (Gathering Wave (Tụ Ba), from `tech:still-moon-tide-scripture`) — `elem/water` tags=[water,wave] cd=5s cost=0.04 c_art=0 | Mechs: empower(3); counters=[tide]; triggers=[art_fired,empowered]
    - *Rule:* Banks a wave (up to 4); your next art or basic hit that lands releases every banked wave as a free Water hit and heals you 2 % per wave. With 2 Tide and either the Deep Lake or 2 Slowed Time on the foe, or 3 Tide (spent) at 70 % health or less, the wave instead crests: it strikes at once for a big hit and banks a surge of two more waves.
  - `brimming-cup` (Brimming Cup (Doanh Bôi), from `tech:still-moon-tide-scripture`) — `elem/water` tags=[water,ward,cup] cd=6s cost=0.04 c_art=0 | Mechs: buff=2stk/10s; steps(2); counters=[tide]; qi_restore=0.1; triggers=[art_fired,overflow,shield_broken]
    - *Rule:* Restores 10 % linh lực, raises a body shield of 10 % health and gives 2 Water stacks; overflowing linh lực spills as a free hit and a broken shield bursts and heals 3 %. Fired again with 2 Tide while nearly full of linh lực or in the Deep Lake, it overflows as a hit; fired a third time with 3 Tide and a shield standing or half health it crashes down and renews the shield.
  - `swelling-tide-palm` (Swelling Tide Palm (Doanh Triều Chưởng), from `tech:still-moon-tide-scripture`) — `elem/water` tags=[palm,water,heavy] cd=4s cost=0.05 c_art=1.6 | Mechs: empower(2); counters=[tide]; triggers=[art_fired,heal_restored]
    - *Rule:* Every Water art you fire, and every time you are healed (once a pulse), adds a Tide; Tide has no cap. With 5 Tide and 3 Water stacks the palm breaks them as five waves, eats the Water stacks for a free hit each and returns 3 % linh lực; with 3 Tide at 60 % health or less it breaks three waves.
  - `answering-palm` (Answering Palm (Ứng Hưởng Chưởng), from `tech:hundred-echo-palm-scripture`) — `phys/-` tags=[palm,echo] cd=3s cost=0.03 c_art=1.5 | Mechs: steps(2); counters=[echo]; triggers=[art_fired,art_fired,step_unlocked]
    - *Rule:* Every palm art you fire counts toward an echo; on the third your last art fires again at 60 % and the count resets. The palm itself falls plain, then as a Ringing Palm at 3.5 times, then as a Thousand Echo at 6 times that also repeats your last art whole, opened by echoes counted, three scripture arts within 2 s, a Slowed foe, four different arts in one pulse, or a Rolling Barrage Fist just fired.
  - `twin-shadow-fist` (Twin Shadow Fist (Song Ảnh Quyền), from `tech:hundred-echo-palm-scripture`) — `phys/-` tags=[fist,summon,shadow,palm] cd=8s cost=0.04 c_art=1.6 | Mechs: counters=[tempo]; triggers=[art_fired,crit,hit_landed]
    - *Rule:* A fist hit that calls a shadow double for 12 s, which strikes every 2.5 s. Each crit of your arts quickens the double by 12 % for 4 s (stacking), and each pulse the double lands a hit writes a Tempo for the Barrage Fist.
  - `rolling-barrage-fist` (Rolling Barrage Fist (Cổn Liên Quyền), from `tech:hundred-echo-palm-scripture`) — `phys/-` tags=[fist,quick,barrage,palm] cd=6s cost=0.04 c_art=0.9 | Mechs: steps(2); counters=[tempo]; charges=4; triggers=[art_fired,art_fired,crit]
    - *Rule:* Holds 4 charges of a quick fist hit; each firing adds 6 % crit for 4 s (stacking), crits shorten your other arts' timers, and every fist art you fire writes a Tempo (no cap). The fist falls plain, then as a Cascade at 4 times (4 Tempo), then as a Hundred-Fist Rain of four hits that each strike at 3 times (8 Tempo, three scripture arts within 2 s, or a foe Slowed 3 deep).

### 4. Gear & Artifact Sets
- **Named `hs-mirror-of-seas-and-fields`** — Mirror of Seas and Fields (Thương Tang Kính) (G4, base `kinh`, el `-`, fam `general`) [unique, holder=doan_thuong_hai(MATCH)] | Mods: soul_res_pct +14; resist_pct +18 [loi]; than_thuc_pct +8; status_resist_pct +10
  - *Item Effect* **The Blue Sea Becomes Mulberry Fields**: Mirror of Seas and Fields: once per fight, the first Thunder strike that lands on you pours into the mirror instead (refunded in full) and raises a stance ward (8 % of max health). Out of combat, still-water scrying is Event Engine content.
- **Named `hs-pool-bell`** — Bell of the Still Pool (Đàm Ảnh Chung) (G4, base `chuong`, el `thuy`, fam `water`) [unique, holder=doan_thuong_hai(MATCH)] | Mods: linh_luc_regen_inc_pct +18; stack_effect_pct +26 [thuy, buff]; than_thuc_pct +6; resist_pct +150 [lightning]
- **Named `hs-scorched-robe`** — His Master's Scorched Robe (Tiêu Sư Bào) (G4, base `dao_bao`, el `thuy`, fam `water`) [unique, holder=doan_thuong_hai(MATCH)] | Mods: khi_huyet_pct +16; defense_pct +10; healing_pct +10; soul_res_pct +14
- **Artifact Sets (Active & Partial):**
  - **The Still Pool (Đàm Ảnh Tam Vật)** (`hs-still-pool`, 3/3 — COMPLETE) | Equipped: `hs-mirror-of-seas-and-fields, hs-pool-bell, hs-scorched-robe`
    - *Unlocked (2pc):* linh_luc_regen_inc_pct +8; resist_pct +60 [lightning]
    - *Unlocked (3pc):* none | Effect **Hears and Answers (Văn Thanh Ứng)**: The Still Pool, full set (3 pieces): the first attack aimed at you in a fight is avoided with 1 decoy and answered with a Cold tide palm (0.9 c Cold) that lays 2 Water stacks (8 s). Each Thunder strike you take restores 3 % of your max linh lực.
    - *Set Story:* His master's robe, the mirror that took the bolt, and the bell he sank in the pool after he went blind. Gathered by grief, not made; whole while he sits by the water.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `thuy` · **Targets (7):** 2 keystones, 5 notables
  - **KEYSTONE `9003` Rising Tide (Triều Dâng)**: linh_luc_pct +25; linh_luc_regen_pct +1.09 | Effect **Rising Tide (Triều Dâng)**: While your linh lực is above half, your Water stacks count double. Closes: while it is below half, your Water stacks do nothing. | **CLOSES (Downside):** while your linh lực is below half, your Water buff stacks do nothing
  - **KEYSTONE `5508` Still Water (Tĩnh Thủy)**: linh_luc_pct +30; linh_luc_regen_pct +0.87 | Effect **Still Water (Tĩnh Thủy)**: Linh lực lost to a full pool restores health at half that amount. Closes (tree keystone): healing taken from every other source -50 %. | **CLOSES (Downside):** healing taken from other sources -50 %
  - `notable 5269` **Sleeping Lotus (Thụy Liên)**: attack_pct +6 [thuy]; breakthrough_chance +0.8
  - `notable 4940` **Reflected Moon (Thủy Nguyệt)**: ngo_tinh +0.8; evade_pct +2.6
  - `notable 4947` **Mirror Lake (Kính Hồ)**: soul_res_pct +6.6; evade_pct +2.6 | Effect **Reflection (Phản Chiếu)**: After you evade, your next art deals L5 +15, once per evade.
  - `notable 5000` **Dao in Dreams (Mộng Trung Ngộ Đạo)**: cultivation_speed_pct +0.9
  - `notable 843` **Storm Heart (Lôi Tâm)**: resist_pct +150 [lightning]; breakthrough_chance +0.8
- **The Way:** canonical=`kiep` · facet=`Kiếp Hậu (After the Calamity) / Kiếp Khí` · unlocked=`kiep` · scripted=`none`
  - **Way `kiep` (Kiếp Đạo — Độ Kiếp):** Calamity — Crossing the Calamity. Self-imposed combat Trials, high-stakes breakthrough gambles, permanent Calamity Marks, and Calamity Qi forged from surviving disasters. (theme_stats: `attack_pct, crit_damage_pct, dao_tam, health_regen_pct, khi_huyet_pct, ngo_tinh, resist_pct, status_resist_pct, tam_ma_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `57860.9` (Global Rank `#21`, Realm Pct `60.0%`, vs Realm Median `1.005x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`7` · mechanic_arts=`7` · roles=`companion_summon, counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, charges, counters, debuff, effects, empower, heal, qi_restore, shield, states, steps, summon`
- **Synergy & Coherence:** focal=`water` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`8` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`apex`
- **Synergy Summary:** Water · 5-layer synergy · 7 mechanic arts (9 roles) · 100% coherent · 60% realm Elo
- **Next Build Level Gaps (blocking BL10):** `lv10_authored_diagram` (tactics): Hand-authored Combat Formation Diagram (cast_builds.diagram, cast_builds.gd:236) [diagram=none]

---

## #07 — Thang Vô Tạ (湯無謝) [`thang_vo_ta`] · Group: `apex_lv9`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 1) · Age 300y · Sex `M` · Tier `A` · CL `8` / BL `9`
- **Name Gloss:** Owes no thanks (from the founder's saying: the fee is the whole of the thanks)
- **Sect / Rank / Role:** Phất Y Cốc (chinh/minor; Valley of the Brushed Sleeve) | Rank: tong_chu | Role: Head of Phất Y Cốc since 1090, sword cultivation and swordsmen for hire; the valley's one Wind root
- **Wants:** To put the whole of the Brushed Sleeve Step into Lộ Khinh Trần before Cửu Cao can say the boy was theirs, and to keep the valley out of the Pivot's war with Thính Vũ.
- **Secret:** Since the winter of 1199 he has held the founder's robe open for Lộ Khinh Trần, whose breath of Wind is far under the bar the robe answers to, by lending each fold his own Wind. Each fold costs him what a season of seclusion would have given him, and the boy bleeds at the nose after it; Liêu Vọng Phong (lieu_vong_phong) holds the lamp at the hall door. And he lost on Cùng Mục Phong: on the third day Tư Không cut his left sleeve through and then lowered his sword, called it even and walked away without a sect, so that the valley would keep its head. The mended seam is under his arm.
- **Authored Build Thesis (`build_note`):** The silent sword of Phất Y: a pure blade who held Tư Không Hạc Niên for three days with the same afterimage art.
- **Traits:** `personality`: Reclusive: stealth +1.6; travel_speed_pct -8; Humble: tam_ma_resist_pct +1.6; mi_luc -2.4; Brave: khi_huyet_pct +4; evade_pct -1.6 | `calling`: Duelist: evade_pct +0.8; tam_ma_resist_pct -0.8 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat; Humbled: tam_ma_resist_pct +0.8; mission_income_pct -1.7; trigger: defeated_by_lesser | `upbringing`: Wild-raised: Raised by hunters or beasts in the wilds; reads tracks before letters. (companion_health_pct +6; travel_speed_pct +4) | `talent`: Keen (T1): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +6) | `path`: Sword heart: Has become one with the sword; thinks in cuts. (attack_pct +6 [sword]; crit_chance_pct +3) | `lifestyle`: Pilgrim: Walks to sacred summits and old ruins; never stays long. (travel_speed_pct +5) | `coping`: Cold detachment: Copes by feeling nothing at all; people notice. (tam_ma_resist_pct +4; mi_luc -5)

### 2. Stats & Foundation
- **Archetype:** `kiem_tu` · **Root Elements:** kim:86 · **Variant Roots:** phong:56
- **Thiên Phú (6 stats):** ngo_tinh:76, can_cot:66, than_hon:68, khi_van:52, dao_tam:80, mi_luc:44
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `contract-sword-canon`** — Contract Sword Canon (Khế Kiếm Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: attack_pct +10; attack_pct +6 [sword]; crit_chance_pct +5 [sword]; evade_pct +4; linh_luc_regen_inc_pct +3 | Unlocks: `final-count, step-back`
  - *Tech Effect* **Serve a Term**: Contract Sword Canon (layer 1): each pulse you are Pressing (or evade an attack, at most 1 per pulse) and landed no art hit serves 1 Term (Khoản); each enemy art hit you take strikes 1 Term off.
- **AUX_1 `afterimage-sword-canon`** — Afterimage Sword Canon (Tàn Ảnh Kiếm Kinh) (Tier 2, Layer 9/12) | Passives/Bonuses: attack_pct +10; khi_huyet_pct +10; crit_chance_pct +9 [sword]; crit_damage_pct +30 [sword]; art_speed_pct +10; status_duration_pct +15 | Unlocks: `flurry-stance, phantom-sword, triple-draw, flying-sword`
- **AUX_2 `brushed-sleeve-step`** — Brushed Sleeve Step (Phất Y Bộ) (Tier 2, Layer 7/12) | Passives/Bonuses: attack_pct +10; travel_speed_pct +12; evade_pct +5; art_speed_pct +10 [sword]; attack_pct +8 [kim]; stack_duration_pct +12 [phong, debuff]; basic_speed_pct +12 | Unlocks: `brush-the-sleeve, a-thousand-sleeves`
- **Unlocked Combat Arts (9 total):**
  - `final-count` (Final Count (Tận Số), from `tech:contract-sword-canon`) — `elem/metal` tags=[kim,sword,heavy] cd=7s cost=0.05 c_art=2.2 | Mechs: debuff=2stk/6s; empower(1); counters=[term,term_struck]; triggers=[always,always,hit_landed,was_evaded]
    - *Rule:* A finishing Metal strike that lays 2 Metal debuff stacks for 6 s and spends all served Terms: each Term adds 18 % damage and 6 % crit chance to the strike. At 5 or more Terms, the strike hits 1.6 times as hard, bypasses 40 % of ward shields and penetrates 80 points of defence.
  - `step-back` (Step Back (Thoái Bộ), from `tech:contract-sword-canon`) — `elem/metal` tags=[kim,sword,movement] cd=1.55s cost=0.02 c_art=0 | Mechs: triggers=[art_fired,broken,hit_landed]
    - *Rule:* A quick movement step back: puts you in Pressing and grants 18 evade for 1.5 s. After your hit makes the foe Broken or drains the foe's main ward (linh lực at or below 5 %, once per fight), you gain 35 evade for 1 s.
  - `flurry-stance` (Flurry Stance (Loạn Đao Thế), from `tech:afterimage-sword-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `phys/-` tags=[saber,stance] cd=4s cost=0.03 c_art=1.2 | Mechs: states=[flurry]; triggers=[art_fired]
    - *Rule:* Firing it enters Flurry, firing it again leaves it. In Flurry your basic attack is 25 % faster, hits a tenth harder and returns linh lực, but your plain sword and broad saber arts are suppressed.
  - `phantom-sword` (Phantom Sword (Huyễn Ảnh Kiếm), from `tech:afterimage-sword-canon`) — `phys/-` tags=[sword,echo,afterimage] cd=3s cost=0.04 c_art=1.2 | Mechs: steps(2); counters=[afterimage]; triggers=[hit_landed,crit,crit]
    - *Rule:* Each of its hits and each crit of yours leaves an Afterimage; on a crit with 3 Afterimages, your last art fires again at 60 % and spends them. Fired with 4 Afterimages, Flurry Stance on, or 3 Bleed on the foe it hits 1.3 times as hard; the firing after that needs 7 Afterimages and either three canon arts in one pulse, you at 40 % health or less, or Flurry on; it spends 6 Afterimages and is three cuts of 2.8 times the force.
  - `triple-draw` (Triple Draw (Tam Bạt Đao), from `tech:afterimage-sword-canon`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `phys/-` tags=[saber,heavy,burst] cd=6s cost=0.03 c_art=1.4 | Mechs: empower(1); statuses=[bleed(s)]; counters=[draw]; charges=3; triggers=[art_fired,hit_landed]
    - *Rule:* Holds 3 charges; a spent charge returns after the minimum cooldown and all return after 6 s. Each draw in the last 4 s adds a 0.15-coefficient cut to the hit, and a draw with 2 draws in 4 s and either 2 Bleed on the foe, three canon arts in one pulse, or you at 40 % health or less hits 1.9 times as hard.
  - `flying-sword` (Flying Sword (Phi Kiếm), from `tech:afterimage-sword-canon`) — `phys/-` tags=[sword,summon,heavy] cd=8s cost=0.06 c_art=1.5 | Mechs: empower(1); counters=[afterimage]; triggers=[art_fired,hit_landed]
    - *Rule:* Strikes once, then sends out a flying sword that hits every 1.5 s for 12 s; each firing adds another sword with no cap, and sword hits leave Afterimages. With 3 Afterimages and either three canon arts in one pulse, 4 Bleed on the foe, or 10 s since the last firing, the strike hits 2.8 times as hard and sends out 2 extra swords.
  - `brush-the-sleeve` (Brush the Sleeve (Phất Y), from `tech:brushed-sleeve-step`) **[STRIPPED BY only_tag='sword' (Ten Thousand Swords Return (Vạn Kiếm Quy Tông))]** — `elem/wind` tags=[phong,ward,movement] cd=5s cost=0.03 c_art=0 | Mechs: triggers=[art_fired,decoy_struck]
    - *Rule:* A sweep of the grey sleeve grants 1 decoy that turns the next attack aimed at you; when a decoy takes a hit, your Metal arts cast 25 % faster for 2 s.
  - `a-thousand-sleeves` (A Thousand Sleeves (Thiên Tụ), from `tech:brushed-sleeve-step`) — `elem/wind` tags=[phong,sword,movement] cd=7s cost=0.04 c_art=1.5 | Mechs: debuff=2stk/6s; counters=[thousand_sleeves]; triggers=[art_fired,hit_landed,pulse]
    - *Rule:* A sweeping Wind cut (2 Wind debuffs for 6 s) that fills the air with sleeves for 4 s: grants 1 decoy, +20 evade and 15 dampen_taken, and each direct hit you land (up to 2 per pulse) triggers an afterimage Force strike (c 0.4).
  - `blade-thousand-cut-return` (Thousand-Cut Return (Thiên Trảm Hồi), from `item:blade-thousand-cut-sword`) — `elem/metal` tags=[kim,sword,artifact] cd=5s cost=0.05 c_art=1.8 | Mechs: debuff=3stk/6s; steps(1); counters=[afterimage]; triggers=[hit_landed]
    - *Rule:* A Metal cut that lays 3 Metal debuff stacks for 6 s; each hit leaves an Afterimage. With 15 Metal debuff stacks on the foe, and either 3 Afterimages or two Afterimage Sword Canon arts fired in the last second, the sword gathers every cut: it spends 10 of the stacks and falls 4 times as hard.

### 4. Gear & Artifact Sets
- **Named `blade-thousand-cut-sword`** — Thousand-Cut Returning Sword (Thiên Trảm Hồi Kiếm) (G4, base `phi_kiem`, el `-`, fam `blade`) [holder=An elder of a sword sect at Core Formation or above; otherwise Lost in a sword-tomb that no sect has opened(other)] | Mods: attack_pct +24 [sword]; art_speed_pct +16 [sword]; crit_chance_pct +10 [sword]; crit_damage_pct +40 [sword]; stack_effect_pct +20 [kim, debuff]; stack_duration_pct +30 [kim, debuff]
  - *Item Effect* **Marked Prey**: Your hits deal more for each different status of yours on the target: L5 +4 each, cap +16.
- **Named `py-grey-sleeve`** — The Grey Sleeve (Phất Y Bào) (G4, base `dao_bao`, el `phong`, fam `wind`) [unique, holder=thang_vo_ta(MATCH)] | Mods: evade_pct +8; art_speed_pct +12 [sword]; khi_huyet_pct +14; basic_speed_pct +12; than_thuc_pct +4
  - *Item Effect* **Gone Before Thanks**: The Grey Sleeve (py-grey-sleeve): when a foe you struck falls Broken (or dies/flees), you vanish for 2 s: you gain 1 decoy and +40 evade for 2 s, and your next Metal strike is a certain critical hit.
- **Named `py-sleeve-token`** — Token from the Hall of Sleeves (Tụ Đường Phù) (G3, base `ngoc_boi`, el `phong`, fam `wind`) [unique, holder=thang_vo_ta(MATCH)] | Mods: evade_pct +6; art_speed_pct +10 [phong]; than_thuc_pct +4; khi_huyet_pct +10
- **Artifact Sets (Active & Partial):**
  - **Grey Sleeve and Seal (Phất Y Khế Ấn)** (`py-grey-seal`, 2/2 — COMPLETE) | Equipped: `py-grey-sleeve, py-sleeve-token`
    - *Unlocked (2pc):* crit_chance_pct +4 [sword]; evade_pct +3 | Effect **The Last Step (Chung Bộ)**: Grey Sleeve and Seal (py-grey-seal, 2 pieces): after you vanish or evade an attack, your next sword art within 2 s deals 30 % more damage; if a hit makes the foe Broken, you vanish again. Return to the Scabbard (Quy Sao): after 3 s without firing a damaging art, the foe counts as unstruck again (first sword art cannot be evaded) and that counts as a vanish.
    - *Set Story:* The founder's robe and a sleeve of the dead. The robe passes head to head; the sleeve is chosen from the beams by each new head, and no head says whose. He fights with the Thousand-Cut Sword beside them.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `kim` · **Targets (7):** 1 keystones, 6 notables
  - **KEYSTONE `4677` Ten Thousand Swords Return (Vạn Kiếm Quy Tông)**: attack_pct +37.5 [sword]; artifact_attack_pct +41.6 | Effect **Ten Thousand Swords Return (Vạn Kiếm Quy Tông)**: Your sword arts deal L5 +8 for each sword artifact you carry, cap +32. Closes: only arts with the sword tag may be slotted; your wards are 30 % weaker. | **CLOSES (Downside):** only arts with the sword form tag may be slotted; wards -30 %
  - `notable 725` **Edge of Autumn (Thu Nhận)**: can_cot +1.33; attack_pct +6 [sword]
  - `notable 1441` **Sword Spine (Kiếm Tích)**: can_cot +1.33; crit_chance_pct +4
  - `notable 4280` **Sword Bow (Kiếm Cung)**: attack_pct +6 [sword]; crit_chance_pct +6 [sword]
  - `notable 4278` **Piercing the Willow (Xuyên Dương)**: attack_pct +6 [sword]; accuracy_pct +8
  - `notable 4032` **Twin Arms in Harmony (Song Khí Hợp Bích)**: attack_pct +3 [sword]
  - `notable 808` **Wind Rider (Kỵ Phong)**: evade_pct +2.6; escape_pct +4
- **The Way:** canonical=`dong_tinh` · facet=`Tĩnh Cực Sinh Động (Stillness Bursting into Motion)` · unlocked=`dong_tinh` · scripted=`none`
  - **Way `dong_tinh` (Động Tĩnh Đạo — Tĩnh Như Xử Nữ, Động Như Thoát Thố):** Motion and Stillness — Still as a Maiden, Swift as a Fleeing Hare. Alternating Motion and Stillness stances, coiled-spring L5 bursts, unmoving basic-attack scaling, and pure-stance keystones. (theme_stats: `art_speed_pct, attack_pct, block_rating, crit_chance_pct, crit_damage_pct, defense_pct, evade_pct, health_regen_pct, linh_luc_regen_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `35483.2` (Global Rank `#141`, Realm Pct `51.0%`, vs Realm Median `1.003x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`9` · mechanic_arts=`6` · roles=`companion_summon, counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike` · distinct_mechanics=`counters, debuff, effects, empower, steps, summon`
- **Synergy & Coherence:** focal=`sword` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`22` matched / `0` dead) · only_tag_stripped=`3` · mimic_rating=`apex`
- **Synergy Summary:** Sword · 5-layer synergy · 6 mechanic arts (7 roles) · 100% coherent · 51% realm Elo · 3 stripped by only_tag
- **Next Build Level Gaps (blocking BL10):** `lv10_authored_diagram` (tactics): Hand-authored Combat Formation Diagram (cast_builds.diagram, cast_builds.gd:236) [diagram=none]

---

## #08 — Hàn Tử Ngưu (韓子牛) [`han_tu_nguu`] · Group: `apex_lv9`

### 1. Character & Lore Context
- **Identity:** Realm `hoa_than` (Hóa Thần stage 1) · Age 820y · Sex `M` · Tier `A` · CL `9` / BL `9`
- **Name Gloss:** Ox-Son (plain rustic name like a caravan hand; townsfolk call him Lão Hàn)
- **Sect / Rank / Role:** Unaffiliated / Rogue | Rank: - | Role: A loud, sun-baked wandering swordsman drinking on credit at Đà Linh Trấn's caravan gate who insists he only knows "one straight cut" — until a great sect oversteps or an ancient threat stirs beneath the sand.
- **Wants:** To drink every honest jar of frontier wine before his legs give out, find one stubborn fool worth teaching his straight cut, and keep the desert rift beneath Mai Sa Bảo shut without dragging ordinary folk into it.
- **Secret:** Taught his first straight cut by a nameless wandering survivor of fallen Cửu Thiều Cung (destroyed by Thiên Xu in 340), he swore off sect banners forever. In 874, when rebel Phá Quân Môn was purged, he walked in alone to pull three village children out, split their blood-array in a single stroke — cracking his own left palm meridian, which he hides by cradling his wine gourd left-handed — and vanished before Thiên Xu's banners arrived so they took the credit. Every winter since, he quietly walks out alone to Mai Sa Bảo to cut back a leaking desert rift, laughing off anyone who asks where he goes.
- **Authored Build Thesis (`build_note`):** A wandering desert swordsman who insists he only knows one straight cut: an Evade -> Counter-Crit -> Wine Sustain -> One Straight Cut engine pairing Gale-Edge Sword Heart and Ten Thousand Swords Return with Keen Edge, Called Blow, Light Feet, Wind Rider, and three interlocking frontier relics (Blunt-Back Iron Blade, Cracked Sorghum Wine Gourd, Rain-Weathered Bamboo Hat).
- **Traits:** `personality`: Brave: khi_huyet_pct +4; evade_pct -1.6; Gregarious: travel_speed_pct +8; stealth -1.6; Generous: mi_luc +2.4; mission_income_pct -3.4; Indulgent: mi_luc +2.4; khi_huyet_pct -4; Compassionate: healing_pct +4.8; mission_income_pct -3.4 | `calling`: Wanderer: travel_speed_pct +4; mission_income_pct -1.7 | `fate_given`: Pure-hearted: dao_tam +2.66; world_price: deceptions against them ×1.5 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat; Battle-hardened: status_resist_pct +3; healing_taken_pct -2.4; trigger: war_victory | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Iron-framed (T3): Bone and body (căn cốt) gift. (can_cot +20; khi_huyet_pct +8); Dao-hearted (T3): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +20; tam_ma_resist_pct +12) | `path`: Sword heart: Has become one with the sword; thinks in cuts. (attack_pct +6 [sword]; crit_chance_pct +3); Tribulation survivor: Faced heaven's lightning and lived (crossing a great gate or surviving a failed wave). (khi_huyet_pct +4; status_resist_pct +4); Body-tempered: Has tempered flesh and bone as hard as the art; takes blows others die of. (khi_huyet_pct +6; defense_pct +4) | `lifestyle`: Drinker: Loves spirit wine more than is wise. (mi_luc +2; cultivation_speed_pct -2) | `health`: Old wound: A wound that never closed properly; aches before rain. (khi_huyet_pct -4) | `coping`: Drowns in wine: Copes with grief or failure by drinking. (cultivation_speed_pct -3)

### 2. Stats & Foundation
- **Archetype:** `kiem_tu` · **Root Elements:** kim:82, tho:66, hoa:62 · **Variant Roots:** phong:90
- **Thiên Phú (6 stats):** ngo_tinh:88, can_cot:92, than_hon:82, khi_van:76, dao_tam:96, mi_luc:68
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `one-cut-wandering-sword-canon`** — One-Cut Wandering Sword Canon (Nhất Trảm Du Kiếm Kinh) (Tier 3, Layer 14/15) | Passives/Bonuses: attack_pct +16; khi_huyet_pct +12; tam_ma_resist_pct +12; attack_pct +12 [sword]; crit_chance_pct +8 [sword]; crit_damage_pct +28 [sword]; pierce_pct +8; art_speed_pct +10 [phong]; evade_pct +6 | Unlocks: `quick-draw-cut, notch-the-foe, sheathed-edge, through-the-mountain`
  - *Tech Effect* **Gale-Edge Sword Heart (Phong Nhận Kiếm Tâm)**: One-Cut Wandering Sword Canon: every art with the metal tag also gains the wind (phong) tag and counts as Wind for Wind-scoped modifiers and effects.
- **AUX_1 `lone-branch-sword`** — Lone Branch Sword (Độc Chi Kiếm) (Tier 1, Layer 9/9) | Passives/Bonuses: attack_pct +10; attack_pct +6 [sword]; crit_chance_pct +6 [sword]; crit_damage_pct +15 [sword]; art_cost_pct -5 [sword]; pierce_pct +4 | Unlocks: `bare-winter, last-blossom`
- **AUX_2 `gale-step-sword-rite`** — Gale-Step Sword Rite (Phong Bộ Kiếm Quyết) (Tier 2, Layer 12/12) | Passives/Bonuses: attack_pct +10; travel_speed_pct +12; evade_pct +5; art_speed_pct +10 [sword]; attack_pct +10 [phong]; crit_damage_pct +15 [sword]; stack_duration_pct +15 [phong, buff] | Unlocks: `a-thousand-sleeves`
- **Unlocked Combat Arts (7 total):**
  - `quick-draw-cut` (Quick Draw Cut (Tật Xuất Kiếm Trảm), from `tech:one-cut-wandering-sword-canon`) — `phys/metal` tags=[metal,sword,quick (+granted:wind,phong)] cd=1.5s cost=0.02 c_art=1.6 | Mechs: straight strike/effect
    - *Rule:* A fast, cheap Physical sword hit: the main source of crit rolls.
  - `notch-the-foe` (Notch the Foe (Khắc Ngân), from `tech:one-cut-wandering-sword-canon`) — `phys/metal` tags=[metal,sword (+granted:wind,phong)] cd=5s cost=0.02 c_art=1.58 | Mechs: debuff=3stk/8s
    - *Rule:* A Physical sword hit that lays 3 Metal debuff stacks (+1.8 % Physical damage taken each) for 8 s.
  - `sheathed-edge` (Sheathed Edge (Nhập Sao Nhận), from `tech:one-cut-wandering-sword-canon`) — `phys/metal` tags=[metal,sword,held (+granted:wind,phong)] cd=3s cost=0.03 c_art=1.1 | Mechs: steps(2); counters=[temper]; triggers=[crit]
    - *Rule:* Every crit you land banks a keen strike, up to 4; your next art fired releases them all as free Physical hits of 0.5 coefficient. Fired again with 4 Temper or 2 Sundered on the foe it draws twice as hard, and the firing after that, with 3 Temper and either three scripture arts fired in one pulse or you at 40 % health or less, draws three and a half times as hard.
  - `through-the-mountain` (Through the Mountain (Xuyên Sơn), from `tech:one-cut-wandering-sword-canon`) — `phys/metal` tags=[metal,sword,heavy,pierce (+granted:wind,phong)] cd=8s cost=0.1 c_art=5.15 | Mechs: bypass=0.1
    - *Rule:* A heavy Physical hit that passes 10 % of the foe's ward (bypass). The heavy blow of a piercing build; Notch the Foe's stacks set it up.
  - `bare-winter` (Bare Winter (Đông Lõa), from `tech:lone-branch-sword`) — `phys/metal` tags=[metal,sword (+granted:wind,phong)] cd=4s cost=0.03 c_art=1.6 | Mechs: counters=[has_companion]; triggers=[hit_landed,was_evaded,always]
    - *Rule:* A stark Metal sword cut. While you fight with no bonded companion, your sword arts cost 15 % less linh lực and deal 15 % more damage (latching off if a non-Flying-Sword companion acts).
  - `last-blossom` (Last Blossom (Tàn Mai), from `tech:lone-branch-sword`) — `phys/metal` tags=[metal,sword,heavy (+granted:wind,phong)] cd=5s cost=0.04 c_art=1.8 | Mechs: counters=[last_blossom_saved]; triggers=[down]
    - *Rule:* A heavy Metal sword cut. Once per fight, a killing blow leaves you at 1 health and stops the foe's clock for 1 s, during which your sword arts deal double damage.
  - `a-thousand-sleeves` (A Thousand Sleeves (Thiên Tụ), from `tech:gale-step-sword-rite`) — `elem/wind` tags=[phong,sword,movement] cd=7s cost=0.04 c_art=1.5 | Mechs: debuff=2stk/6s; counters=[thousand_sleeves]; triggers=[art_fired,hit_landed,pulse]
    - *Rule:* A sweeping Wind cut (2 Wind debuffs for 6 s) that fills the air with sleeves for 4 s: grants 1 decoy, +20 evade and 15 dampen_taken, and each direct hit you land (up to 2 per pulse) triggers an afterimage Force strike (c 0.4).

### 4. Gear & Artifact Sets
- **Named `hs-blunt-back-iron-blade`** — Blunt-Back Iron Blade (Độn Bối Thiết Đao) (G4, base `phi_kiem`, el `kim`, fam `sword`) [unique, holder=han_tu_nguu(MATCH)] | Mods: attack_pct +24 [sword]; crit_chance_pct +10 [sword]; crit_damage_pct +36 [sword]; pierce_pct +12
  - *Item Effect* **Notched Iron Answers**: Blunt-Back Iron Blade: when you evade an attack (3 s cooldown), your next sword art within 4 s gains guaranteed crit and +25 % more damage.
- **Named `hs-cracked-sorghum-gourd`** — Cracked Sorghum Wine Gourd (Liệt Khẩu Cao Lương Hồ Lô) (G4, base `ho_lo`, el `phong`, fam `wind`) [unique, holder=han_tu_nguu(MATCH)] | Mods: linh_luc_pct +16; health_regen_inc_pct +26; art_speed_pct +10; khi_huyet_pct +12
  - *Item Effect* **A Mouthful of Frontier Wine**: Cracked Sorghum Wine Gourd: when you land a critical hit with a wind-tagged art (3 s cooldown), restore 3.5 % maximum health and 3.5 % maximum linh lực, and gain +12 evade for 3 s.
- **Named `hs-rain-weathered-bamboo-hat`** — Rain-Weathered Bamboo Hat (Vũ Tích Trúc Lạp) (G4, base `dao_bao`, el `phong`, fam `wind`) [unique, holder=han_tu_nguu(MATCH)] | Mods: evade_pct +12; resist_pct +15 [loi]; status_resist_pct +14; soul_res_pct +12
  - *Item Effect* **Shedding the Storm**: Rain-Weathered Bamboo Hat: when you evade an attack (6 s cooldown), gain 2 Wind buff stacks for 8 s and 15 % incoming damage reduction for 3 s.
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `kim` · **Targets (12):** 3 keystones, 9 notables
  - **KEYSTONE `9000` Keen Edge (Lợi Phong)**: pierce_pct +25; crit_damage_pct +83.3 | Effect **Keen Edge (Lợi Phong)**: Your hits ignore the foe's block. Closes: your own block rating counts nothing. | **CLOSES (Downside):** your own block rating counts nothing
  - **KEYSTONE `4678` Called Blow (Báo Chiêu)**: crit_damage_pct +83.3; art_speed_pct +41.6 | Effect **Called Blow (Báo Chiêu)**: Your crit chance is counted on a visible meter, not rolled (Effects Formulas A). Closes: crit chance cap 0.50 -> 0.35. | **CLOSES (Downside):** crit chance cap 0.50 -> 0.35
  - **KEYSTONE `4677` Ten Thousand Swords Return (Vạn Kiếm Quy Tông)**: attack_pct +37.5 [sword]; artifact_attack_pct +41.6 | Effect **Ten Thousand Swords Return (Vạn Kiếm Quy Tông)**: Your sword arts deal L5 +8 for each sword artifact you carry, cap +32. Closes: only arts with the sword tag may be slotted; your wards are 30 % weaker. | **CLOSES (Downside):** only arts with the sword form tag may be slotted; wards -30 %
  - `notable 725` **Edge of Autumn (Thu Nhận)**: can_cot +1.33; attack_pct +6 [sword]
  - `notable 4270` **Sword Rainbow (Kiếm Hồng)**: crit_chance_pct +6 [sword]; attack_pct +6 [sword]
  - `notable 4246` **Sword Heart (Kiếm Tâm)**: attack_pct +6 [sword]; crit_damage_pct +20 [sword]
  - `notable 4250` **Sword Intent (Kiếm Ý)**: attack_pct +7.5 [sword]; crit_chance_pct +4.5 [sword]
  - `notable 799` **Wind Start (Phong Khởi)**: attack_pct +8 [phong]; evade_pct +2.6
  - `notable 801` **Wind Edge (Phong Nhận)**: attack_pct +8 [phong]; crit_chance_pct +4
  - `notable 810` **Wind Root (Phong Căn)**: attack_pct +10 [phong]; art_speed_pct +5
  - `notable 797` **Light Feet (Khinh Túc)**: evade_pct +2.6; art_speed_pct +6.6
  - `notable 808` **Wind Rider (Kỵ Phong)**: evade_pct +2.6; escape_pct +4
- **The Way:** canonical=`kiem` · facet=`Kiếm Ý (Sword Intent) / Kiếm Tâm (Sword Heart)` · unlocked=`kiem` · scripted=`none`
  - **Way `kiem` (Kiếm Đạo — Kiếm Tâm Thông Minh):** The Sword — a Sword Heart, Clear and Bright. Precision blades, flying swords, cold steel, edge body, and unmoving sword intent. (theme_stats: `accuracy_pct, art_cost_pct, art_speed_pct, artifact_attack_pct, attack_pct, block_rating, body_shield_pct, crit_chance_pct, crit_damage_pct, khi_huyet_pct, pierce_pct, soul_res_pct, tam_ma_resist_pct, than_thuc_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `102508.5` (Global Rank `#3`, Realm Pct `33.3%`, vs Realm Median `0.938x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`7` · mechanic_arts=`6` · roles=`companion_summon, counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, bypass, counters, debuff, effects, heal, qi_restore, steps, summon`
- **Synergy & Coherence:** focal=`sword` (4 layers) · enabler_layers=`4` · coherence=`100.0%` (`26` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`apex`
- **Synergy Summary:** Sword · 4-layer synergy · 6 mechanic arts (8 roles) · 100% coherent · 33% realm Elo
- **Next Build Level Gaps (blocking BL10):** `lv10_authored_diagram` (tactics): Hand-authored Combat Formation Diagram (cast_builds.diagram, cast_builds.gd:236) [diagram=none]

---

## #09 — Ung Hạc Minh (雍鶴鳴) [`ung_hac_minh`] · Group: `apex_lv9`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 0) · Age 190y · Sex `F` · Tier `A` · CL `8` / BL `9`
- **Name Gloss:** The crane cries (Kinh Thi)
- **Sect / Rank / Role:** Cửu Cao Phái (chinh/minor; School of the Nine Marshes) | Rank: tong_chu | Role: Head of Cửu Cao Phái since 1095, crane riders and beast tamers; rider of the crane king Thanh Điền
- **Wants:** To bring the old cranes home from the vein circuit before it kills them, without failing the Pivot.
- **Secret:** The founder's flight ledger for 803-806 records Tinh Tủy Mạch flown over every week and found empty: no guard, no fire, no tents. She knows the Pivot's watch was not kept, and she has not told Hình Thủ Tinh, who believes it has never been withdrawn.
- **Authored Build Thesis (`build_note`):** The crane rider: fast on the wind, kind to every beast, and the one crane king that lets no one else ride it fights beside her.
- **Traits:** `personality`: Compassionate: healing_pct +4.8; mission_income_pct -3.4; Gregarious: travel_speed_pct +8; stealth -1.6; Brave: khi_huyet_pct +4; evade_pct -1.6 | `calling`: Beast tamer: companion_health_pct +3; mi_luc -1.2 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Fate-touched (T3): Fortune (khí vận) gift; tier 3 overlaps v1 Heaven-favoured and replaces it for new records. (khi_van +20; co_duyen_pct +14) | `path`: Beast-bonded: Shares a life-bond with a spirit beast; feels its hurt. (companion_health_pct +12) | `lifestyle`: Hunter: Hunts spirit beasts for sport and parts. (attack_pct +2 [creature]; travel_speed_pct +2)
- **Owned Spirit Beasts:** Thanh Điền (`thanh_dien`, crane king (hạc vương), ket_dan s1, strikes=phong, power_share=0.5): A companion share under Formulas J: Wind strikes on the rider's basic_cooldown; it takes the rider's attack_pct [companion]; 'beside you' (duel-readings R1) counts it. A Crane for the Rider (crane-bond-rite) reads its hits through the `crane` tag, and Rider and King (cc-green-field-riders set) answers each evade with one of its Wind strikes.

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** moc:60 · **Variant Roots:** phong:76
- **Thiên Phú (6 stats):** ngo_tinh:64, can_cot:60, than_hon:70, khi_van:66, dao_tam:62, mi_luc:78
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `gale-courier-scripture`** — Gale Courier Scripture (Phong Sứ Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: linh_luc_pct +10; evade_pct +5; basic_speed_pct +10; stack_effect_pct +8 [phong]; art_speed_pct +6 [quick] | Unlocks: `swallow-stance, hundred-feather-flurry, three-step-chase, held-breath`
- **AUX_1 `crane-bond-rite`** — Crane Bond Rite (Hạc Khế Thuật) (Tier 1, Layer 9/9) | Passives/Bonuses: khi_huyet_pct +10; attack_pct +8 [companion]; evade_pct +4; art_speed_pct +6 [phong]; stack_effect_pct +8 [phong, buff] | Unlocks: `crane-descends, cry-in-the-nine-marshes`
  - *Tech Effect* **A Crane for the Rider**: Crane Bond Rite (passive art, layer 2): each hit your crane companion lands gives you 1 Wind buff stack for 4 s, at most 2 a pulse. When you fire Crane Descends with no bonded crane companion, it calls a crane spirit that fights with you as a companion for 8 s (coefficient 0.5, Wind strikes), once every 20 s.
- **AUX_2 `slow-hour-scripture`** — Slow Hour Scripture (Trì Thời Kinh) (Tier 2, Layer 5/12) | Passives/Bonuses: khi_huyet_pct +8; tam_ma_resist_pct +8; evade_pct +4; status_duration_pct +10 [curse]; art_speed_pct +10; leech_health_pct +10; healing_pct +12 | Unlocks: `trailing-gale, gale-sprite, echo-of-the-dodge`
- **Unlocked Combat Arts (10 total):**
  - `swallow-stance` (Swallow Stance (Yến Hành Thế), from `tech:gale-courier-scripture`) — `elem/wind` tags=[wind,step,stance] cd=4s cost=0.02 c_art=0 | Mechs: states=[swallow]; triggers=[art_fired,evaded]
    - *Rule:* A stance you toggle: basic attacks are 10 % faster and you gain 12 evade, but your arts are 25 % slower. In it each evade gives 1 Wind buff stack for 5 s, up to 3 a pulse.
  - `hundred-feather-flurry` (Hundred-Feather Flurry (Bách Vũ Loạn Phong), from `tech:gale-courier-scripture`) — `elem/wind` tags=[wind,palm,quick] cd=6s cost=0.04 c_art=0.8 | Mechs: steps(2); counters=[feather]; triggers=[hit_landed,evaded,art_fired]
    - *Rule:* Every basic attack that lands, and every evade (twice a pulse at most), gathers a Feather with no cap; firing the art releases one 0.1-strength hit per Feather and spends them. Fired with 5 Feathers or in Swallow Stance it hits 2 times as hard, and the firing after that, with 8 Feathers and also a Slowed foe, Swallow Stance or three courier arts fired in one pulse, burns 3 of your Wind stacks (a 0.4 hit for each one burned) to hit 3.5 times as hard.
  - `three-step-chase` (Three-Step Chase (Tam Bộ Truy Phong), from `tech:gale-courier-scripture`) — `elem/wind` tags=[wind,step,dash,quick] cd=9s cost=0.03 c_art=0.8 | Mechs: counters=[stride]; charges=3; triggers=[art_fired,always]
    - *Rule:* Holds 3 charges: fire all three in quick succession, each giving +20 evade for 2 s. Each Stride in the last 6 s makes your dash arts hit 4 % more.
  - `held-breath` (Held Breath (Bế Tức Phong), from `tech:gale-courier-scripture`) — `elem/wind` tags=[wind,palm,quick,held] cd=3s cost=0.02 c_art=0.9 | Mechs: empower(1); counters=[breath]; triggers=[evaded,evaded,art_fired]
    - *Rule:* Each evade banks a Breath (up to 10): your next art fired, any art, spends them all as one 0.2 hit and 1 Wind stack for 4 s per Breath (Breath is only counted out when Held Breath itself fires). Held Breath hits 3.5 times as hard with 2 Breath counted and also Swallow Stance, a Slowed foe, 3 Wind stacks or three courier arts fired in one pulse.
  - `crane-descends` (Crane Descends (Hạc Giáng), from `tech:crane-bond-rite`) — `elem/wind` tags=[wind,crane,quick] cd=5s cost=0.04 c_art=1.5 | Mechs: statuses=[off_guard(1s)]; triggers=[art_fired]
    - *Rule:* Calls the bonded crane down on the foe: a Wind strike that delays its next ready art by 0.3 s and leaves it Off Guard for 1 s; while the crane circles for 4 s, you gain 8 evade points and 10 % art speed.
  - `cry-in-the-nine-marshes` (Cry in the Nine Marshes (Cửu Cao Minh), from `tech:crane-bond-rite`) — `elem/wind` tags=[wind,crane] cd=6s cost=0.04 c_art=1.2 | Mechs: buff=1stk/6s; triggers=[art_fired]
    - *Rule:* The crane's cry (not counted as music): a brief Wind burst that grants 1 Wind buff stack for 6 s, delays the foe's next ready art by 0.8 s, and refreshes your own buff batches.
  - `trailing-gale` (Trailing Gale (Lưu Phong Chướng), from `tech:slow-hour-scripture`) — `elem/wind` tags=[wind,seal,curse] cd=4s cost=0.03 c_art=1.2 | Mechs: steps(2); statuses=[slowed_time(3s)]; triggers=[evaded]
    - *Rule:* Hits and lays 2 Slowed Time on the foe. While the foe is Slowed, each time you evade pushes their longest timer back 0.5 s, up to twice a pulse. Fired into a Slowed or dry foe it hits 2 times as hard and delays their longest timer 1 s; the firing after that, at 3 Slowed Time and also 5 Slowed Time, three slow-hour arts in one pulse or 3 Echoes, hits 3.5 times as hard and delays every timer 1 s.
  - `gale-sprite` (Gale Sprite (Phong Linh Đồng), from `tech:slow-hour-scripture`) — `elem/wind` tags=[wind,summon,companion] cd=8s cost=0.05 c_art=1 | Mechs: triggers=[art_fired,always,evaded]
    - *Rule:* Calls a sprite for 12 s that strikes for 0.45 each second. Every 2 Wind buff stacks you hold make it strike 8 % faster, and each evade makes it 15 % faster for 3 s.
  - `echo-of-the-dodge` (Echo of the Dodge (Hồi Phong Ảnh), from `tech:slow-hour-scripture`) — `elem/wind` tags=[wind,song,quick] cd=3s cost=0.02 c_art=1.2 | Mechs: empower(1); counters=[echo]; triggers=[evaded,crit,art_fired]
    - *Rule:* Every evade and every crit counts an Echo, with no cap. Firing this art replays your previous art once for each Echo, each at 25 % strength, and spends them. It hits 3.5 times as hard with 3 Echoes and also a Slowed foe or Swallow Stance up.
  - `wind-heron-takes-wing` (Heron Takes Wing (Lộ Khởi Phong), from `item:wind-heron-fan`) — `elem/wind` tags=[wind,artifact,quick] cd=5s cost=0.04 c_art=1.9 | Mechs: steps(1); triggers=[art_fired]
    - *Rule:* Counts as a Gale Courier Scripture art. A quick Wind sweep that gives you 2 Wind buff stacks for 6 s. With 5 Feathers, and either Swallow Stance up or three courier arts fired in one pulse, the heron takes wing: 3.5 times as hard, burning 3 of your Wind stacks.

### 4. Gear & Artifact Sets
- **Named `cc-green-field-bell`** — Green Field Bell (Thanh Điền Linh) (G4, base `chuong`, el `phong`, fam `wind`) [unique, holder=ung_hac_minh(MATCH)] | Mods: art_speed_pct +14 [phong]; stack_effect_pct +24 [phong, buff]; than_thuc_pct +6; evade_pct +5; linh_luc_regen_inc_pct +10
  - *Item Effect* **The King Answers**: Green Field Bell: once a fight, on your first crane art, ringing the bell calls the crane king Thanh Điền to strike the foe with Wind (1.2 coefficient Force hit) and for 8 s any crane art you use strikes twice.
- **Named `cc-crane-down-robe`** — Robe of Crane Down (Hạc Nhung Bào) (G3, base `dao_bao`, el `phong`, fam `wind`) [unique, holder=ung_hac_minh(MATCH)] | Mods: evade_pct +6; khi_huyet_pct +12; health_regen_inc_pct +20; resist_pct +100 [cold]
- **Named `wind-heron-fan`** — Nine-Gale Heron Fan (Cửu Phong Lộ Phiến) (G4, base `phien`, el `phong`, fam `wind`) [holder=A Wind sect elder at Core Formation or above; otherwise Lost in a cliff-top ruin where the wind never stops(other)] | Mods: attack_pct +19 [phong]; art_speed_pct +14 [phong]; basic_speed_pct +20; evade_pct +6; stack_effect_pct +25 [phong, buff]; linh_luc_regen_inc_pct +10
  - *Item Effect* **Phantom Dodge (Ảnh Tị)**: Each basic attack of yours that lands counts as an evade for your arts' counters and held payloads, at most twice a pulse. Closes: you evade 10 pp less. | **Closes:** You evade 10 pp less.
- **Artifact Sets (Active & Partial):**
  - **Rider of the Green Field (Thanh Điền Kỵ Cụ)** (`cc-green-field-riders`, 2/2 — COMPLETE) | Equipped: `cc-green-field-bell, cc-crane-down-robe`
    - *Unlocked (2pc):* evade_pct +4; attack_pct +8 [companion] | Effect **Rider and King (Kỵ Vương Đồng Phong)**: Rider of the Green Field, full set (2 pieces): while a bonded crane companion fights with you, each attack you evade is answered by one Wind strike at the attacker (0.6 coefficient Force free hit, at most once a second), and you regain 1 % of your health each second.
    - *Set Story:* The founder's bell, which the king wears on its leg, and the robe of the marsh's down. Whole only while the king lets her ride: if Thanh Điền chooses another rider, the bell goes with him. She fights with the catalogue's Heron Fan with them.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `phong` · **Targets (8):** 1 keystones, 7 notables
  - **KEYSTONE `6619` Sun and Rain (Nhật Vũ)**: health_regen_inc_pct +83.3; linh_luc_regen_inc_pct +31.2 | Effect **Sun and Rain (Nhật Vũ)**: Your health regeneration also restores linh lực, at half the amount (as a share of each pool). Closes: maximum linh lực -30 %. | **CLOSES (Downside):** maximum linh lực -30 %
  - `notable 808` **Wind Rider (Kỵ Phong)**: evade_pct +2.6; escape_pct +4
  - `notable 6475` **Wind Sickle (Phong Liêm)**: evade_pct +2.6; attack_pct +8 [phong]
  - `notable 6505` **Beast Den (Thú Huyệt)**: companion_power_pct +10; companion_health_pct +15
  - `notable 6145` **Swaying Bamboo (Diêu Trúc)**: art_speed_pct +10 [moc]; evade_pct +2.6
  - `notable 6557` **Spirit Lantern (Linh Đăng)**: companion_health_pct +15; attack_pct +6 [companion]
  - `notable 6559` **Totem Pole (Đồ Đằng Trụ)**: attack_pct +6 [companion]; companion_power_pct +10
  - `notable 6666` **Reed Shoot (Vi Nha)**: health_regen_pct +0.4; breakthrough_chance +0.8
- **The Way:** canonical=`thu` · facet=`Linh Khế (Spirit Bond)` · unlocked=`thu` · scripted=`none`
  - **Way `thu` (Thú Đạo — Bách Thú):** Beasts — a Hundred Beasts. Companion-carry power caps, home Pack scaling, Beast Body morphs, lifelong Beast Soul bonds, and creature hunting. (theme_stats: `attack_pct, companion_health_pct, companion_power_pct, companion_speed_pct, crit_damage_pct, health_regen_pct, khi_huyet_pct, taming_chance, than_thuc_pct, travel_speed_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `40878.1` (Global Rank `#85`, Realm Pct `79.3%`, vs Realm Median `1.155x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`10` · mechanic_arts=`10` · roles=`companion_summon, counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, charges, counters, effects, empower, heal, qi_restore, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`wind` (5 layers) · enabler_layers=`5` · coherence=`93.8%` (`15` matched / `1` dead) · only_tag_stripped=`0` · mimic_rating=`apex`
- **Synergy Summary:** Wind · 5-layer synergy · 10 mechanic arts (8 roles) · 94% coherent · 79% realm Elo
- **Dead Scoped Mods:** `tree:6145:art_speed_pct['moc']`
- **Next Build Level Gaps (blocking BL10):** `lv10_authored_diagram` (tactics): Hand-authored Combat Formation Diagram (cast_builds.diagram, cast_builds.gd:236) [diagram=none]

---

## #10 — Hồ Tùng Nguyệt (胡松月) [`ho_tung_nguyet`] · Group: `apex_lv9`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 2) · Age 400y · Sex `F` · Tier `A` · CL `7` / BL `9`
- **Name Gloss:** The moon through the pines
- **Sect / Rank / Role:** Tùng Đào Cung (chinh/great; Palace of the Pine Waves) | Rank: truong_lao | Role: First elder of Tùng Đào Cung (age 400) and keeper of the Hall of Voices, where the unwritten canon is taught
- **Wants:** To know how much of the pines' canon Thúy Vi has written down from the Cold Ford families, and to bring that book home or burn it.
- **Secret:** She pays the spy from the Coiled Root Hall's purse, telling Nhiếp Cô Tân the boy is learning Thúy Vi's Haze Walk for his winter crossing. She has no intention of giving Nhiếp the Walk. What she asks the boy for, in every letter, is the shelf list.
- **Authored Build Thesis (`build_note`):** The sect's first elder and favourite teacher: gentle rain, deep linh lực, and dreams that cultivate on the road.
- **Traits:** `personality`: Diligent: mission_income_pct +3.4; healing_taken_pct -4.8; Forgiving: healing_taken_pct +4.8; status_resist_pct -6; Gregarious: travel_speed_pct +8; stealth -1.6 | `calling`: Teacher: healing_pct +2.4; cultivation_speed_pct -0.5 | `upbringing`: Merchant's child: Raised behind a counter; counts in their sleep. (mission_income_pct +8) | `talent`: Brilliant (T2): Comprehension (ngộ tính) gift. (ngo_tinh +12; cultivation_speed_pct +3) | `lifestyle`: Born teacher: Cannot see talent without wanting to shape it. (cultivation_speed_pct +1)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** thuy:76, moc:62 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:70, can_cot:55, than_hon:62, khi_van:55, dao_tam:68, mi_luc:72
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `pine-wave-true-canon`** — Pine Wave True Canon (Tùng Đào Chân Kinh) (Tier 3, Layer 9/15) | Passives/Bonuses: linh_luc_pct +16; khi_huyet_pct +12; lifespan_years +12; healing_pct +10; attack_pct +10 [moc]; attack_pct +8 [thuy]; stack_duration_pct +16 [moc, buff]; linh_luc_regen_inc_pct +12 | Unlocks: `second-spring, rooted-form, gathering-wave, ten-thousand-pines-answer, the-wave-comes-back`
  - *Tech Effect* **Answering Wave**: Pine Wave True Canon layer 4 passive art: each heal from your arts lays one Wood stack on the foe per 1 % of your health restored and gives you one Water stack.
- **AUX_1 `returning-wake-verse`** — Returning Wake Verse (Hồi Lưu Thi) (Tier 0, Layer 6/6) | Passives/Bonuses: art_speed_pct +9 [thuy]; attack_pct +3 [thuy]; crit_damage_pct +10 [thuy] | Unlocks: `backwash-seal`
- **AUX_2 `pine-rain-canon`** — Rain on the Pine Sea Canon (Tùng Hải Vũ Kinh) (Tier 2, Layer 7/12) | Passives/Bonuses: linh_luc_pct +14; herb_growth_pct +15; healing_pct +8; linh_luc_regen_inc_pct +12; stack_duration_pct +12 [moc, debuff]; status_resist_pct +8 | Unlocks: `brimming-cup, rain-through-the-needles, the-road-in-a-dream`
- **Unlocked Combat Arts (9 total):**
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
  - `brimming-cup` (Brimming Cup (Doanh Bôi), from `tech:pine-rain-canon`) — `elem/water` tags=[water,ward,cup] cd=6s cost=0.04 c_art=0 | Mechs: buff=2stk/10s; steps(2); counters=[tide]; qi_restore=0.1; triggers=[art_fired,overflow,shield_broken]
    - *Rule:* Restores 10 % linh lực, raises a body shield of 10 % health and gives 2 Water stacks; overflowing linh lực spills as a free hit and a broken shield bursts and heals 3 %. Fired again with 2 Tide while nearly full of linh lực or in the Deep Lake, it overflows as a hit; fired a third time with 3 Tide and a shield standing or half health it crashes down and renews the shield.
  - `rain-through-the-needles` (Rain Through the Needles (Vũ Xuyên Châm), from `tech:pine-rain-canon`) — `elem/water` tags=[water,field,heal] cd=12s cost=0.05 c_art=0 | Mechs: states=[pine-rain]; counters=[pine_rain,pine_rain_tick]; triggers=[art_fired,art_fired,always,pulse,pulse,pulse]
    - *Rule:* Lays a 10 s rain field: restores 1 % health and 1 % linh lực each second, adds 1 Ice debuff stack (Water's debuff, Effects rule 9a) to the foe every 2 s, and doubles the duration of Wood stacks laid while the rain runs (sets Field state only if no stance is active).
  - `the-road-in-a-dream` (The Road in a Dream (Mộng Lộ), from `tech:pine-rain-canon`) — `elem/water` tags=[water,dream] cd=10s cost=0.035 c_art=0 | Mechs: buff=1stk/8s; triggers=[art_fired,pulse]
    - *Rule:* Gives 1 Water buff stack, grows your ward by 6 % of maximum health and prevents cooldown delays for 2 s; once per fight, wakes immediately from Sleep, Charmed, Silence or Sealed Meridian, cleansing that lock and growing your ward by 12 % of maximum health (out-of-combat seclusion cultivation while travelling is non-combat).

### 4. Gear & Artifact Sets
- **Named `td-pine-rain-fan`** — Fan of Rain on the Pines (Tùng Vũ Phiến) (G3, base `phien`, el `thuy`, fam `water`) [unique, holder=ho_tung_nguyet(MATCH)] | Mods: healing_pct +14; linh_luc_regen_inc_pct +14; stack_effect_pct +14 [thuy, buff]; linh_luc_pct +8
  - *Item Effect* **Cool the Burn**: Fan of Rain on the Pines: your heals also remove one Fire stack from you.
- **Named `td-quy-dieu-pearl`** — Pearl of Quy Điểu (Quy Điểu Châu Bội) (G3, base `ngoc_boi`, el `thuy`, fam `water`) [unique, holder=ho_tung_nguyet(MATCH)] | Mods: linh_luc_pct +10; linh_luc_regen_inc_pct +12; than_thuc_pct +4
- **Named `td-hall-of-voices-robe`** — Robe of the Hall of Voices (Thanh Đường Bào) (G3, base `dao_bao`, el `thuy`, fam `water`) [unique, holder=ho_tung_nguyet(MATCH)] | Mods: healing_pct +10; defense_pct +8; soul_res_pct +15; khi_huyet_pct +8
- **Artifact Sets (Active & Partial):**
  - **Rain over the Long Lake (Trường Hồ Vũ)** (`td-rain-over-long-lake`, 3/3 — COMPLETE) | Equipped: `td-pine-rain-fan, td-quy-dieu-pearl, td-hall-of-voices-robe`
    - *Unlocked (2pc):* healing_pct +6; linh_luc_regen_inc_pct +8
    - *Unlocked (3pc):* none | Effect **Voice in the Rain**: Rain over the Long Lake, full set: while your Pine Rain falls, each heal you receive also gives you one Water buff stack and restores 1 % of your maximum linh lực; heals on you below a third of your health are 25 % stronger.
    - *Set Story:* The teaching fan, the pearl from home and the robe of the Hall of Voices, gathered over three centuries. All are Hồ Tùng Nguyệt's, and the hall expects them to pass to whoever keeps it after her.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `thuy` · **Targets (7):** 1 keystones, 6 notables
  - **KEYSTONE `9003` Rising Tide (Triều Dâng)**: linh_luc_pct +25; linh_luc_regen_pct +1.09 | Effect **Rising Tide (Triều Dâng)**: While your linh lực is above half, your Water stacks count double. Closes: while it is below half, your Water stacks do nothing. | **CLOSES (Downside):** while your linh lực is below half, your Water buff stacks do nothing
  - `notable 6169` **Pine Bark (Tùng Bì)**: can_cot +1.33; status_resist_pct +20 [poison]
  - `notable 6166` **Pine Strength (Tùng Lực)**: can_cot +1.66; khi_huyet_pct +5
  - `notable 6170` **Pine Needle Tea (Tùng Châm Trà)**: status_resist_pct +20 [poison]; health_regen_inc_pct +13.3
  - `notable 5351` **Timely Rain (Thời Vũ)**: healing_pct +8; health_regen_inc_pct +13.3
  - `notable 5374` **Nourishing Rain (Cam Lâm)**: health_regen_inc_pct +13.3; healing_taken_pct +8
  - `notable 5000` **Dao in Dreams (Mộng Trung Ngộ Đạo)**: cultivation_speed_pct +0.9
- **The Way:** canonical=`mong` · facet=`Mộng (Dream) / Tỉnh (Waking)` · unlocked=`mong` · scripted=`none`
  - **Way `mong` (Mộng Đạo — Hồ Điệp Mộng):** Dream — the Butterfly Dream. An opening 6-second Dream that rewinds half the damage taken, butterfly evade scaling, dreamscape grounds, health-loss swaps, and clean waking. (theme_stats: `art_speed_pct, attack_pct, crit_chance_pct, evade_pct, formation_power_pct, health_regen_pct, khi_huyet_pct, ngo_tinh, soul_res_pct, status_resist_pct, tam_ma_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `42198.7` (Global Rank `#76`, Realm Pct `83.8%`, vs Realm Median `1.193x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`9` · mechanic_arts=`9` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, cleanse, counters, debuff, effects, empower, guards, heal, qi_restore, shield, states, steps`
- **Synergy & Coherence:** focal=`water` (5 layers) · enabler_layers=`5` · coherence=`87.5%` (`7` matched / `1` dead) · only_tag_stripped=`0` · mimic_rating=`apex`
- **Synergy Summary:** Water · 5-layer synergy · 9 mechanic arts (8 roles) · 88% coherent · 84% realm Elo
- **Dead Scoped Mods:** `tech:pine-wave-true-canon:stack_duration_pct['moc', 'buff']`
- **Next Build Level Gaps (blocking BL10):** `lv10_authored_diagram` (tactics): Hand-authored Combat Formation Diagram (cast_builds.diagram, cast_builds.gd:236) [diagram=none]

---

## #11 — Đoàn Thanh Lãng (段清浪) [`doan_thanh_lang`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 0) · Age 210y · Sex `M` · Tier `A` · CL `6` / BL `8`
- **Name Gloss:** Clear waves (Khuất Nguyên: when the water is clear, wash your hat strings)
- **Sect / Rank / Role:** Trạc Anh Đài (trung/minor; Terrace Where the Hat Strings Are Washed) | Rank: tong_chu | Role: Head of Trạc Anh Đài since 1080; sea hunter of the frost coast; sworn brother of Băng Tâm's Thẩm Hàn Giang
- **Wants:** To keep the terrace from selling the Old Ivory's calf to Thiên Bảo, and to keep it out of the Pavilion's succession. Under that, to meet the Old Ivory once more in a boat and learn whether he would throw the iron or cut again.
- **Secret:** He knows Liễu Ngư Ca is Hàn Giang Môn's heir and has sworn to fight for him. Thẩm does not know he knows.
- **Authored Build Thesis (`build_note`):** The frost-coast sea hunter: a harpoon that binds the foe (it cannot flee) and makes its soonest art wait 0.3 s, and a body hardened by cold water.
- **Traits:** `personality`: Diligent: mission_income_pct +3.4; healing_taken_pct -4.8; Peaceable: cultivation_speed_pct +1; status_resist_pct -6; Humble: tam_ma_resist_pct +1.6; mi_luc -2.4 | `calling`: Wanderer: travel_speed_pct +4; mission_income_pct -1.7 | `gained`: Sworn sibling: healing_pct +2.4; mission_income_pct -1.7; trigger: sworn_oath; Oath-bound: tam_ma_resist_pct +0.8; escape_pct -1.2; trigger: heart_oath | `upbringing`: Merchant's child: Raised behind a counter; counts in their sleep. (mission_income_pct +8) | `talent`: Robust (T2): Bone and body (căn cốt) gift. (can_cot +12; khi_huyet_pct +4) | `path`: Body-tempered: Has tempered flesh and bone as hard as the art; takes blows others die of. (khi_huyet_pct +6; defense_pct +4) | `lifestyle`: Hunter: Hunts spirit beasts for sport and parts. (attack_pct +2 [creature]; travel_speed_pct +2) | `health`: Old wound: A wound that never closed properly; aches before rain. (khi_huyet_pct -4)

### 2. Stats & Foundation
- **Archetype:** `the_tu` · **Root Elements:** thuy:72, kim:56 · **Variant Roots:** bang:42
- **Thiên Phú (6 stats):** ngo_tinh:58, can_cot:74, than_hon:60, khi_van:60, dao_tam:70, mi_luc:56
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `still-moon-tide-scripture`** — Still Moon Tide Scripture (Tĩnh Nguyệt Triều Kinh) (Tier 2, Layer 9/12) | Passives/Bonuses: linh_luc_pct +12; khi_huyet_pct +10; art_speed_pct +12 [thuy]; healing_pct +14; health_regen_inc_pct +18; stack_duration_pct +10; linh_luc_regen_inc_pct +3 | Unlocks: `deep-lake-stance, gathering-wave, brimming-cup, swelling-tide-palm`
- **AUX_1 `canglang-body-canon`** — Canglang Washing Body Canon (Thương Lãng Trạc Thể Kinh) (Tier 1, Layer 7/9) | Passives/Bonuses: khi_huyet_pct +12; health_regen_inc_pct +12; resist_pct +75 [cold]; body_shield_pct +8; status_resist_pct +8; defense_pct +3 | Unlocks: `wash-the-hat-strings, wash-the-feet, ninth-fathom`
- **AUX_2 `whale-line-harpoon`** — Whale-Line Harpoon Rite (Kình Tác Lao Pháp) (Tier 1, Layer 7/9) | Passives/Bonuses: attack_pct +8; attack_pct +6 [physical]; pierce_pct +4; status_duration_pct +12 [curse]; art_speed_pct +5 [physical] | Unlocks: `throw-the-iron, haul-in`
- **Unlocked Combat Arts (9 total):**
  - `deep-lake-stance` (Deep Lake Stance (Thâm Hồ Thế), from `tech:still-moon-tide-scripture`) — `elem/water` tags=[water,stance,form] cd=3s cost=0.03 c_art=0 | Mechs: empower(1); states=[deep-lake]; counters=[tide]; triggers=[art_fired,pulse]
    - *Rule:* Firing it enters or leaves the Deep Lake: inside you regenerate and heal faster, gain a Water stack and a Tide every pulse, and deal 30 % less damage. Leaving the lake with 6 Water stacks, 4 Tide or half health or less lets it flow out: one big hit, a free hit per Water stack spent, and a 5 % heal.
  - `gathering-wave` (Gathering Wave (Tụ Ba), from `tech:still-moon-tide-scripture`) — `elem/water` tags=[water,wave] cd=5s cost=0.04 c_art=0 | Mechs: empower(3); counters=[tide]; triggers=[art_fired,empowered]
    - *Rule:* Banks a wave (up to 4); your next art or basic hit that lands releases every banked wave as a free Water hit and heals you 2 % per wave. With 2 Tide and either the Deep Lake or 2 Slowed Time on the foe, or 3 Tide (spent) at 70 % health or less, the wave instead crests: it strikes at once for a big hit and banks a surge of two more waves.
  - `brimming-cup` (Brimming Cup (Doanh Bôi), from `tech:still-moon-tide-scripture`) — `elem/water` tags=[water,ward,cup] cd=6s cost=0.04 c_art=0 | Mechs: buff=2stk/10s; steps(2); counters=[tide]; qi_restore=0.1; triggers=[art_fired,overflow,shield_broken]
    - *Rule:* Restores 10 % linh lực, raises a body shield of 10 % health and gives 2 Water stacks; overflowing linh lực spills as a free hit and a broken shield bursts and heals 3 %. Fired again with 2 Tide while nearly full of linh lực or in the Deep Lake, it overflows as a hit; fired a third time with 3 Tide and a shield standing or half health it crashes down and renews the shield.
  - `swelling-tide-palm` (Swelling Tide Palm (Doanh Triều Chưởng), from `tech:still-moon-tide-scripture`) — `elem/water` tags=[palm,water,heavy] cd=4s cost=0.05 c_art=1.6 | Mechs: empower(2); counters=[tide]; triggers=[art_fired,heal_restored]
    - *Rule:* Every Water art you fire, and every time you are healed (once a pulse), adds a Tide; Tide has no cap. With 5 Tide and 3 Water stacks the palm breaks them as five waves, eats the Water stacks for a free hit each and returns 3 % linh lực; with 3 Tide at 60 % health or less it breaks three waves.
  - `wash-the-hat-strings` (Wash the Hat Strings (Trạc Anh), from `tech:canglang-body-canon`) — `phys/-` tags=[physical,body,heal,ward] cd=6s cost=0.03 c_art=0 | Mechs: triggers=[art_fired,art_fired]
    - *Rule:* A breath held under pressure: for 4 s your health regenerates by 2.5 % of your maximum health each second and Cold damage taken is halved.
  - `wash-the-feet` (Wash the Feet (Trạc Túc), from `tech:canglang-body-canon`) — `phys/-` tags=[physical,body,stance,ward] cd=6s cost=0.04 c_art=0 | Mechs: states=[wash-the-feet]; counters=[wash_feet_armed]; guards(1); triggers=[art_fired,was_hit,was_hit]
    - *Rule:* A low Composed stance (+10 block): after a damaging hit lands on you in the stance, the next damaging hit taken is turned into body shield (restoring the health lost and adding that amount to your body shield), ending the stance.
  - `ninth-fathom` (Ninth Fathom (Cửu Tầm), from `tech:canglang-body-canon`) — `phys/-` tags=[physical,body,ward,cleanse] cd=6s cost=0.05 c_art=0 | Mechs: counters=[ninth_fathom_used,ninth_fathom_sec]; guards(1); triggers=[art_fired,was_hit,tick_taken,soul_taken]
    - *Rule:* Once a fight: sinks into deep-water calm, clearing every Slowed Time and Drunk stack and taking no damage for 1 s.
  - `throw-the-iron` (Throw the Iron (Phóng Lao), from `tech:whale-line-harpoon`) — `phys/-` tags=[physical,harpoon] cd=4s cost=0.04 c_art=1.35 | Mechs: statuses=[bound(3s),slowed_time(2s)]
    - *Rule:* Throws the harpoon on its qi-woven line for Physical damage, binding the foe (Bound, 3 s, it cannot flee) and slowing its timers (Slowed Time, 2 s).
  - `haul-in` (Haul In (Kéo Tác), from `tech:whale-line-harpoon`) — `phys/-` tags=[physical,harpoon,haul_in] cd=5s cost=0.05 c_art=2.2 | Mechs: empower(1); counters=[line_held]; triggers=[pulse,pulse,always]
    - *Rule:* Tightens the harpoon line for Physical damage; if the foe is Bound, delays its soonest ready art by 0.3 s and deals 60 % more base damage plus 15 % more damage for each second Bound has held.

### 4. Gear & Artifact Sets
- **Named `ta-canglang-harpoon`** — Canglang Harpoon (Thương Lãng Lao) (G3, base `mao`, el `-`, fam `body`) [unique, holder=doan_thanh_lang(MATCH)] | Mods: attack_pct +16 [physical]; crit_damage_pct +20 [physical]; status_duration_pct +12; khi_huyet_pct +8
  - *Item Effect* **The Line Holds**: Canglang Harpoon: while the foe is Bound (it cannot flee), your hits that deal damage heal you for 3 % of the damage dealt.
- **Named `ta-white-whale-coat`** — Coat of the Old Ivory (Lão Nha Kình Bì Giáp) (G3, base `giap`, el `-`, fam `body`) [unique, holder=doan_thanh_lang(MATCH)] | Mods: khi_huyet_pct +12; resist_pct +120 [cold]; body_shield_pct +16; health_regen_inc_pct +20
- **Named `ta-sworn-ice-ring`** — Sworn-Ice Ring (Thệ Băng Giới) (G3, base `nhan`, el `-`, fam `body`) [unique, holder=doan_thanh_lang(MATCH)] | Mods: attack_pct +10 [physical]; khi_huyet_pct +10; health_regen_inc_pct +20; status_duration_pct +12
- **Artifact Sets (Active & Partial):**
  - **Old Ivory Hunt (Lão Nha Liệp)** (`ta-old-ivory-hunt`, 3/3 — COMPLETE) | Equipped: `ta-canglang-harpoon, ta-white-whale-coat, ta-sworn-ice-ring`
    - *Unlocked (2pc):* khi_huyet_pct +6; attack_pct +6 [physical]
    - *Unlocked (3pc):* none | Effect **Drag It to the Ice (Duệ Thượng Băng)**: Old Ivory Hunt, full set (3 pieces): while the foe is Bound (it cannot flee), each second Bound holds you heal 1 % of your health and the foe takes 4 % more Physical damage from you; the bonus lasts while Bound holds and ends when Bound ends.
    - *Set Story:* The founder's harpoon, the coat cut from the strip of hide the Old Ivory left on it, and his sworn brother's ring. Đoàn wears all three on every hunt; he says he will take them off when the whale is dead.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `thuy` · **Targets (6):** 1 keystones, 5 notables
  - **KEYSTONE `9004` Ebb Tide (Triều Rút)**: attack_pct +37.5 [thuy]; art_speed_pct +62.5 [thuy] | Effect **Ebb Tide (Triều Rút)**: The first time in a fight your linh lực falls below 30 %, restore 30 % of it. Closes: maximum linh lực -15 %. | **CLOSES (Downside):** maximum linh lực −15 %
  - `notable 5403` **Ice Pupil (Băng Đồng)**: resist_pct +150 [cold]; khi_huyet_pct +6.6
  - `notable 4384` **Spear Thrust (Thứ Thương)**: attack_pct +5 [physical]; accuracy_pct +8
  - `notable 4974` **Whale Drinks (Kình Ẩm)**: attack_pct +6 [thuy]; leech_linh_luc_pct +2.7
  - `notable 7692` **Plate Ice (Băng Phiến)**: resist_pct +150 [cold]; khi_huyet_pct +6.6
  - `notable 7716` **Ice-Jade Skin (Băng Cơ)**: khi_huyet_pct +6.6; health_regen_pct +0.4
- **The Way:** canonical=`hiep` · facet=`Phù Nhược (Protecting the Weak) / Chính Nghĩa (Justice)` · unlocked=`hiep` · scripted=`none`
  - **Way `hiep` (Hiệp Đạo — Hiệp Cốt):** Chivalry — Bones of a Hero. Formal challenge duels without pills or talismans, defending mortals and weak NPCs, heroic wandering quests, and intimidating renown. (theme_stats: `attack_pct, block_rating, co_duyen_pct, crit_damage_pct, dao_tam, khi_huyet_pct, khi_van, mission_income_pct, pierce_pct, status_resist_pct, travel_speed_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `46388.7` (Global Rank `#57`, Realm Pct `92.9%`, vs Realm Median `1.311x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`9` · mechanic_arts=`9` · roles=`counter_state, debuff_status, defense_guard, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, cleanse, counters, effects, empower, guards, heal, qi_restore, shield, states, statuses, steps`
- **Synergy & Coherence:** focal=`physical` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`12` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Physical · 5-layer synergy · 9 mechanic arts (7 roles) · 100% coherent · 93% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=6/7, keystones=1, aux=2]

---

## #12 — Hùng Phần Vũ (熊焚羽) [`hung_phan_vu`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 0) · Age 220y · Sex `M` · Tier `A` · CL `7` / BL `8`
- **Name Gloss:** Burns the feathers to be reborn
- **Sect / Rank / Role:** Phần Vũ Đường (trung/minor; Hall of the Burning Feathers) | Rank: tong_chu | Role: Founder (1020) and head of Phần Vũ Đường; keeper of the Xích Hà Kỳ; a body cultivator of the vents
- **Wants:** His daughter home, and a hall that holds its own vents and is not a tenant at the palace's door.
- **Secret:** He did not read the Burning Feather Body off the red-stone walls. The founder gave it to him in 1020 with the banner, out of the Hall of Spoils: it is Xích Thành Môn's body canon. The one condition was that Phần Vũ never call itself Xích Thành's heir. The palace wanted the vents held by someone who owed it, and Xích Thành's arts kept where its own disciples would not be seen learning them. This spring he wrote that gift into the hall's answer to the palace's rent, one line in the lease, and the treasurer who keeps the Hall of Spoils' book knows what it means.
- **Authored Build Thesis (`build_note`):** The vent-tempered body: a brave, impatient brawler who stands in the lava, burns, and gets back up.
- **Traits:** `personality`: Brave: khi_huyet_pct +4; evade_pct -1.6; Impatient: travel_speed_pct +8; cultivation_speed_pct -1; Forgiving: healing_taken_pct +4.8; status_resist_pct -6 | `calling`: Duelist: evade_pct +0.8; tam_ma_resist_pct -0.8 | `gained`: Scarred: tam_ma_resist_pct -5.3; trigger: near_death; Grieving: cultivation_speed_pct -3.6; trigger: bereaved | `upbringing`: Street orphan: Survived alone in a city's gutters; trusts no one, misses nothing. (escape_pct +4; stealth +3) | `talent`: Iron-framed (T3): Bone and body (căn cốt) gift. (can_cot +20; khi_huyet_pct +8) | `path`: Body-tempered: Has tempered flesh and bone as hard as the art; takes blows others die of. (khi_huyet_pct +6; defense_pct +4); Fire-tempered: Fire runs hot in them: quick temper, quick pulse, quick hand. (attack_pct +5 [fire]; art_speed_pct +3) | `lifestyle`: Duel-seeker: Travels to fight the strong; collects defeats as gladly as wins. (attack_pct +2) | `health`: Old wound: A wound that never closed properly; aches before rain. (khi_huyet_pct -4)

### 2. Stats & Foundation
- **Archetype:** `the_tu` · **Root Elements:** hoa:76, tho:70 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:56, can_cot:84, than_hon:56, khi_van:58, dao_tam:60, mi_luc:58
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `burning-feather-body-canon`** — Burning Feather Body Canon (Phần Vũ Thể Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: khi_huyet_pct +12; body_shield_pct +8; resist_pct +100 [fire]; health_regen_inc_pct +12; attack_pct +6 [fire]; healing_pct +3 | Unlocks: `feathers-burn, stand-in-the-ash, into-the-vent`
- **AUX_1 `scorch-fist-primer`** — Scorch Fist Primer (Chước Quyền Sơ Giải) (Tier 0, Layer 6/6) | Passives/Bonuses: stack_effect_pct +8; attack_pct +3 [fire]; resist_pen_pct +24 [fire] | Unlocks: `scorch-fist`
- **AUX_2 `red-wall-rebirth`** — Red Wall Rebirth (Xích Thành Niết Bàn) (Tier 2, Layer 4/12) | Passives/Bonuses: khi_huyet_pct +12; defense_pct +10; resist_pct +120 [fire]; healing_pct +12; health_regen_inc_pct +16; attack_pct +8 [fire]; stack_duration_pct +12 [hoa, debuff]; status_resist_pct +5 | Unlocks: `wall-of-red-rock, nirvana-of-the-red-wall`
- **Unlocked Combat Arts (6 total):**
  - `feathers-burn` (Feathers Burn (Vũ Phần), from `tech:burning-feather-body-canon`) — `phys/fire` tags=[fire,fist,body] cd=5s cost=0.04 c_art=2.4 | Mechs: counters=[feather_heat,feathers_burn_up]; convert=fire(50%); triggers=[art_fired,pulse,was_hit,tick_taken,hit_landed,pulse]
    - *Rule:* A half-Physical, half-Fire body fist blow that adds 1 heat stack (feather_heat) and opens a 5 s tempering window: you take 10 % less Fire damage, and each Fire hit (up to 3 a pulse) or Fire Burn tick (up to 2 a pulse) you take adds 1 heat stack. Once a pulse, when a fist art of yours lands, it deals an extra Fire free hit of 0.10 per heat stack carried (no cap; heat cools by 1 each pulse).
  - `stand-in-the-ash` (Stand in the Ash (Lập Tro), from `tech:burning-feather-body-canon`) — `elem/earth` tags=[earth,fire,heal,body] cd=2s cost=0.03 c_art=0 | Mechs: counters=[feather_heat,ash_stood,ash_heal_ticks]; guards(2); triggers=[art_fired,pulse,pulse,pulse]
    - *Rule:* Once per fight, when your health falls to a third or below, you brace in the ash: over the next 3 s you heal 4 % of your maximum health each second plus 0.6 % per heat stack (feather_heat) you carry (no cap).
  - `into-the-vent` (Into the Vent (Nhập Huyệt), from `tech:burning-feather-body-canon`) — `elem/fire` tags=[fire,body,burn] cd=8s cost=0.03 c_art=0 | Mechs: counters=[feather_heat]; triggers=[art_fired,tick_taken,always]
    - *Rule:* Sets yourself alight: lays 10 of your own Burn stacks on you for 6 s (your Burn, your damage, your Fire resistance). Each tick of a Burn you carry, from any source, adds a heat stack (the canon's heat: Feathers Burn's stacks, which add Fire damage to your next blow), up to 3 a pulse. While you carry any Burn, your healing is 30 % increased.
  - `scorch-fist` (Scorch Fist (Chước Hỏa Quyền), from `tech:scorch-fist-primer`) — `phys/fire` tags=[fire,fist] cd=3s cost=0.03 c_art=1.88 | Mechs: debuff=2stk/5s; empower(1); convert=fire(75%)
    - *Rule:* A Physical fist hit of which half is converted to Fire (it meets Physical and Fire defence in halves) and lays 3 Burn stacks for 5 s. While the foe carries 12 Burn stacks or more, the whole hit is Fire.
  - `wall-of-red-rock` (Wall of Red Rock (Xích Nham Bích), from `tech:red-wall-rebirth`) — `elem/fire` tags=[fire,formation,stance] cd=8s cost=0.04 c_art=0 | Mechs: states=[red-rock-field]; counters=[red_rock_wall]; triggers=[art_fired,art_fired,pulse,pulse]
    - *Rule:* Raises a ring of molten rock (a Field, entered when no other stance is held so it never overwrites Mountain Stance) for 6 s; each pulse while it stands, the foe takes 2 Fire Burn stacks (6 s) and 1 Slowed Time (2 s).
  - `nirvana-of-the-red-wall` (Nirvana of the Red Wall (Xích Thành Niết Bàn), from `tech:red-wall-rebirth`) — `elem/fire` tags=[fire,body,heavy] cd=6s cost=0.04 c_art=1.6 | Mechs: debuff=2stk/6s; triggers=[down]
    - *Rule:* A searing Fire strike that lays 2 Burn stacks (6 s). Once per fight, when a blow would put you Down, you burn and rise instead (uses the fight refusal budget): you rise at 50 % health with all debuffs and curses cleansed, the foe's clock stops for 2 s (the engine's reading of the 2 s untargetable burn), and a burst of Fire strikes the foe (free Fire hit of 2.2 plus 6 Burn stacks for 8 s).

### 4. Gear & Artifact Sets
- **Named `pvd-moving-fire-hide`** — Hide Tempered in Moving Fire (Lưu Hỏa Bì Giáp) (G4, base `giap`, el `-`, fam `body`) [unique, holder=hung_phan_vu(MATCH)] | Mods: khi_huyet_pct +16; body_shield_pct +30; resist_pct +150 [fire]; health_regen_inc_pct +30
- **Named `pvd-xich-ha-ky`** — Red Cloud Banner (Xích Hà Kỳ) (G4, base `ky`, el `hoa`, fam `fire`) [unique, holder=hung_phan_vu(MATCH)] | Mods: attack_pct +20 [fire]; art_speed_pct +14 [fire]; stack_effect_pct +24 [hoa, buff]; khi_huyet_pct +12; resist_pct +120 [fire]
  - *Item Effect* **Red Cloud Rising**: Red Cloud Banner (pvd-xich-ha-ky): in a duel (rewritten from 'allies within its cloud' per the one-side-against-one-side ruling, 2026-11-26), every 3 s you gain 1 Fire buff stack of fury (15 s, raising attack) and 1 self-Burn stack (6 s, burning you for a little health each second and feeding Burning Feather heat). Once a fight, if you would go Down and are not already wearing the full Standing in the Fire set (which overrides with a 33 % rise), you rise at 20 % of your maximum health.
- **Named `pvd-cradle-feather`** — Cradle Feather (Hồng Vũ Ngọc Bội) (G3, base `ngoc_boi`, el `hoa`, fam `fire`) [unique, holder=hung_phan_vu(MATCH)] | Mods: attack_pct +14 [physical]; attack_pct +10 [fire]; khi_huyet_pct +10; stack_effect_pct +18 [hoa, buff]
- **Artifact Sets (Active & Partial):**
  - **Standing in the Fire (Lập Hỏa Tam Bảo)** (`pvd-standing-fire`, 3/3 — COMPLETE) | Equipped: `pvd-xich-ha-ky, pvd-moving-fire-hide, pvd-cradle-feather`
    - *Unlocked (2pc):* khi_huyet_pct +8; body_shield_pct +10
    - *Unlocked (3pc):* none | Effect **Burn and Get Back Up (Phần Nhi Khởi)**: Standing in the Fire, full set (3 pieces: pvd-xich-ha-ky, pvd-moving-fire-hide, pvd-cradle-feather): each time your body shield breaks (drops from positive to 0 on a hit taken), you regain 15 % of your maximum health and arm your next fist strike (fist art or basic blow) to deal an extra Fire free hit of 2.0. Once a fight (wearing the Xích Hà Kỳ as part of the set, superseding its 20 % rise), a blow that would put you Down leaves you standing at 33 % of your maximum health.
    - *Set Story:* Two pieces are his own, from the day in 1020 he stood in the vent. The third is the Xích Hà Kỳ, which is not his: Phượng Minh lent it out of the Hall of Spoils, and Xích Thành wove it. The set is whole only while the palace's loan stands.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `hoa` · **Targets (8):** 1 keystones, 7 notables
  - **KEYSTONE `9007` Nirvana (Niết Bàn)**: khi_huyet_pct +50; health_regen_pct +2.02 | Effect **Nirvana (Niết Bàn)**: Once per fight, the blow that would kill you leaves you at 30 % health instead. Closes: healing taken -30 %. | **CLOSES (Downside):** healing taken −30 % (`healing_taken_pct` −30)
  - `notable 2511` **Cinder Petals (Tẫn Biện)**: resist_pct +150 [fire]; khi_huyet_pct +6.6
  - `notable 2513` **Cool Ash (Lãnh Hôi)**: health_regen_pct +0.4; status_resist_pct +20 [burn]
  - `notable 2515` **Ash Lotus (Hôi Liên)**: resist_pct +150 [fire]; health_regen_pct +0.4
  - `notable 2465` **Warm Ash (Ôn Hôi)**: health_regen_pct +0.4; khi_huyet_pct +6.6
  - `notable 1463` **Fire and Earth (Hỏa Thổ)**: attack_pct +6 [hoa]; attack_pct +6 [tho]
  - `notable 3360` **Fired Clay (Đào Thổ)**: attack_pct +6 [tho]; resist_pct +150 [fire]
  - `notable 3366` **Kiln Hill (Diêu Sơn)**: attack_pct +10 [tho, hoa]; khi_huyet_pct +5 | Effect **Burning Ground (Địa Hỏa)**: Your Earth arts leave burning ground: the foe gains 2 Burn stacks, once per art firing.
- **The Way:** canonical=`the` · facet=`Ngọc Tủy (Jade Marrow) / Bất Diệt Thể (Undying Body)` · unlocked=`the` · scripted=`none`
  - **Way `the` (Thể Đạo — Bất Diệt Thể):** Body — the Undying Body. Double-blocking Bronze Skin, regenerating Iron Bones, poison-purging Jade Marrow, max-health Giant strikes, and gearless Bare-Hand mastery. (theme_stats: `attack_pct, block_rating, body_shield_pct, crit_damage_pct, health_regen_pct, khi_huyet_pct, resist_pct, status_resist_pct, timer_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `46388.7` (Global Rank `#58`, Realm Pct `92.9%`, vs Realm Median `1.311x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`6` · mechanic_arts=`6` · roles=`counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, cleanse, convert, counters, debuff, effects, empower, guards, heal, states, statuses`
- **Synergy & Coherence:** focal=`fire` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`15` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Fire · 5-layer synergy · 6 mechanic arts (7 roles) · 100% coherent · 93% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_interactive_loop` (techniques): Deep interactive loop ((arts >=7 OR (arts >=6 & ward/reserve >=1)), combat_roles >=5, distinct_mechanics >=6) [arts=6 (wards+res=0), roles=7/5, dmech=11/6]

---

## #13 — Quản Hoài Sơn (管懷山) [`quan_hoai_son`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 2) · Age 615y · Sex `M` · Tier `A` · CL `7` / BL `8`
- **Name Gloss:** Holds the mountain within
- **Sect / Rank / Role:** Thiên Xu Tông (trung/great; Sect of the Heavenly Pivot) | Rank: thai_thuong | Role: Secluded Grand Elder of Thái Nhất Phong; guardian of the founder's tomb and deep-vein seal stones
- **Wants:** To keep Thái Nhất Phong undisturbed and ensure the Pivot's foundation arrays outlast the current generation's quarrels.
- **Secret:** He still keeps an unsealed copy of Chung Hoài Cực's 672 letter regretting the Cold Ford exception, hidden beneath the founder's offerings so no head can claim the founder was infallible.
- **Authored Build Thesis (`build_note`):** Tomb-peak Grand Elder: an immovable Earth-vein bastion who anchors the Pivot's mountain arrays.
- **Traits:** `personality`: Patient: cultivation_speed_pct +1; travel_speed_pct -8; Stubborn: status_resist_pct +6; escape_pct -2.4; Loyal: mission_income_pct +3.4; escape_pct -2.4 | `calling`: Formation master: formation_power_pct +1.2; escape_pct -1.2 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Sect-raised: Taken in as a child; the sect is the only home they know. (cultivation_speed_pct +3) | `talent`: Robust (T2): Bone and body (căn cốt) gift. (can_cot +12; khi_huyet_pct +4); Unshaken (T2): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +12; tam_ma_resist_pct +6) | `path`: Long-secluded: Spent decades in closed-door cultivation; deep, out of date, awkward. (cultivation_speed_pct +4; mi_luc -4); Array mind: Sees the world as lines and nodes; lays arrays without thinking. (formation_power_pct +8) | `lifestyle`: Gardener: Tends spirit herbs with love; talks to them. (herb_growth_pct +8)

### 2. Stats & Foundation
- **Archetype:** `tran_su` · **Root Elements:** tho:90, kim:78 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:84, can_cot:86, than_hon:82, khi_van:64, dao_tam:90, mi_luc:58
- **Skills:** tran_phap:9

### 3. Techniques & Unlocked Combat Arts
- **MAIN `heavenly-pivot-true-canon`** — Heavenly Pivot True Canon (Thiên Xu Chân Kinh) (Tier 3, Layer 14/15) | Passives/Bonuses: defense_pct +12; than_thuc_pct +12; tam_ma_resist_pct +10; stack_effect_pct +16 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; attack_pct +8 [kim]; damage_more +3 [kim]; linh_luc_regen_inc_pct +16 | Unlocks: `the-pivot-does-not-turn, mountain-stance, weigh-the-heart, north-star-writ, stone-warden-call`
  - *Tech Effect* **The Pole Draws from the Vein (Xu Cực Dẫn Mạch)**: Heavenly Pivot True Canon, a passive art from layer 4 (authored wish d8): while you are Composed, you regain 0.2 % of your maximum linh lực each second for every 3 Earth stacks (Weights) on the foe, rounded down, with no cap.
- **AUX_1 `deep-vein-scripture`** — Deep Vein Scripture (Thâm Mạch Kinh) (Tier 3, Layer 14/15) | Passives/Bonuses: linh_luc_pct +15; lifespan_years +10; tam_ma_resist_pct +10; art_cost_health_pct +30; stack_effect_pct +16 [tho]; stack_duration_pct +20 [tho]; damage_more +2 [tho]; leech_health_pct +10; healing_pct +4 | Unlocks: `quarry-offering, stone-warden-call, millstone-palm, aftershock-slam`
- **AUX_2 `boundary-stele-array-canon`** — Boundary Stele Array Canon (Giới Bi Trận Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: defense_pct +10; than_thuc_pct +10; stack_effect_pct +10 [tho, debuff]; stack_duration_pct +12 [tho, debuff]; status_duration_pct +10 [curse]; art_cost_pct -8 [formation] | Unlocks: `plant-the-stele, no-crossing-the-line, bastion-reprisal`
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
  - `quarry-offering` (Quarry Offering (Thạch Tế), from `tech:deep-vein-scripture`) — `elem/earth` tags=[earth,heavy,offering] cd=5s cost=0.08 c_art=0.8 | Mechs: buff=2stk/10s; steps(2); hp_cost=0.07; triggers=[art_fired,always,step_unlocked,step_unlocked]
    - *Rule:* Costs 7 % of your health as well as linh lực, gives 8 Earth stacks for 15 s, and every 5 Earth stacks you hold make your Earth hits deal 3 % more (no cap). Fired again with 8 stacks it spends 8 for a 1.8 times hit and heals 5 %; then with 14 stacks and either 3 deep-vein arts in 8 s or under 40 % health it spends 14 for a 4.5 times Sundering hit and heals 10 %.
  - `millstone-palm` (Millstone Palm (Ma Thạch Chưởng), from `tech:deep-vein-scripture`) — `elem/earth` tags=[earth,palm,millstone,quick] cd=6s cost=0.07 c_art=0.6 | Mechs: debuff=2stk/6s; statuses=[bleed(s)]; convert=phys(50%); triggers=[hit_landed]
    - *Rule:* Half of this Earth hit lands as Physical, meeting body defences instead, and it lays 2 Earth stacks and a Bleed. Every 4 Earth stacks on the foe grind a further Bleed into it on each landing.
  - `aftershock-slam` (Aftershock Slam (Dư Chấn Kích), from `tech:deep-vein-scripture`) — `elem/earth` tags=[earth,slam,heavy,quake] cd=9s cost=0.08 c_art=0.7 | Mechs: counters=[quake]; triggers=[art_fired,art_fired]
    - *Rule:* Every heavy art you fire, this one included, counts a tremor. Each third tremor repeats the art that just fired at half strength.
  - `plant-the-stele` (Plant the Stele (Lập Bi), from `tech:boundary-stele-array-canon`) — `elem/earth` tags=[earth,formation,stele] cd=3s cost=0.03 c_art=0 | Mechs: counters=[stele,stele_long,true_line]; guards(1); triggers=[art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,always,always,pulse]
    - *Rule:* Gains a Stele charge for 12 s (a self-counter charge with its own timer: no spatial fight). Each Stele planted while others are held costs half again the linh lực of the one before (1.5 times its cost with one held, 2.25 with two, 3.375 with three, and so on; from the sixth held on, 11.4 times), so it is planted only with a fifth of your linh lực in hand. Each Stele held makes your ward hold 8 % more. While you hold two or more, each second the foe gains 1 Earth stack for 8 s and 1 Slowed Time for 2 s (the boundary line it cannot cross unfelt).
  - `no-crossing-the-line` (No Crossing the Line (Bất Việt Giới), from `tech:boundary-stele-array-canon`) — `elem/earth` tags=[earth,formation,seal] cd=8s cost=0.04 c_art=0 | Mechs: counters=[lines]; guards(1); triggers=[art_fired,pulse]
    - *Rule:* Fired only while you hold two or more Stele charges: it lights the lines between them for 6 s. In each second of that window in which the foe acts (fires a damaging or movement art, or evades) while you still hold two or more Stele charges, the foe gains 1 Slowed Time for 3 s and 3 Earth stacks for 8 s.
  - `bastion-reprisal` (Bastion Reprisal (Bích Lũy Báo), from `tech:boundary-stele-array-canon`) — `elem/earth` tags=[earth,ward,bulwark] cd=9s cost=0.06 c_art=2.2 | Mechs: empower(2); counters=[strata]; triggers=[art_fired,shield_broken]
    - *Rule:* Raises a body shield of 12 % of your health; whenever a body shield of yours breaks it bursts into a free Physical hit of 2.5, 6 Earth stacks on the foe and 2 Strata. If the wall still stands (10 % of health) or you hold Mountain Stance the slam hits 3 times as hard, and spending 8 of your Earth stacks makes it a further 2.5 times.
  - `earth-mooring-drop` (Mooring Drop (Mao Trầm Địa), from `item:earth-mountain-mooring-anchor`) — `phys/earth` tags=[earth,artifact,heavy,slow] cd=6s cost=0.05 c_art=2.4 | Mechs: steps(1); counters=[strata]; triggers=[art_fired,step_unlocked]
    - *Rule:* Counts as a Mountain Heart Canon art. The anchor drops as a Physical hit and lays 2 Strata. With 5 Strata, and the foe Slowed 2 deep, Mountain Stance, or two canon arts fired in the last 4 s, it moors the foe: spends 5 Strata for a hit 2.8 times as hard, 2 Slowed Time and a 1.5 s delay on every foe art.
- **Equipped Wards:**
  - `gate-screen` (Gate Screen (Môn Bình Chướng), from `earth-unmoving-gate-shield`) (payload=, model=reserved)
  - `boulder-shell` (Boulder Shell (Cự Thạch Xác), from `earth-boulder-ring-mail`) (payload=phys:105, model=cast)

### 4. Gear & Artifact Sets
- **Named `earth-unmoving-gate-shield`** — Unmoving Gate Shield (Bất Động Môn Thuẫn) (G4, base `thuan`, el `tho`, fam `earth`) [holder=The gate guardian of an Earth sect, a Core Formation elder; otherwise Lost in a flooded quarry(other)] | Mods: body_shield_pct +40; defense_pct +10; khi_huyet_pct +15; resist_pct +150 [physical]; block_rating +5
  - *Item Effect* **Shattering Ward**: When one of your shields breaks, it bursts against the enemy: free Force hit, c_trig 0.6, 1 a pulse, 3 a fight.
  - *Item Effect* **Unmoved Stance (Bất Động Thế)**: The art-speed and basic-speed penalties of your stances do not apply to you. Closes: your evade is 0 while a stance is on. | **Closes:** Your evade is 0 while a stance is on.
- **Named `earth-boulder-ring-mail`** — Boulder-Ring Mail (Cự Thạch Hoàn Giáp) (G3, base `giap`, el `tho`, fam `earth`) | Mods: defense_pct +10; resist_pct +150 [physical]; khi_huyet_pct +15; health_regen_inc_pct +25; than_thuc_pct +2
  - *Item Effect* **Iron Skin Renewed**: When you fire an art with a Physical part, your body shield regains 2 % of maximum health, once a pulse.
- **Named `earth-mountain-mooring-anchor`** — Mountain-Mooring Anchor (Hệ Sơn Mao) (G3, base `mao`, el `tho`, fam `earth`) | Mods: attack_pct +16 [tho]; stack_effect_pct +30 [tho, debuff]; stack_duration_pct +30 [tho, debuff]; art_speed_pct +12 [tho]; than_thuc_pct +2; khi_huyet_pct +4
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `tho` · **Targets (8):** 5 keystones, 3 notables
  - **KEYSTONE `8999` Layered Earth (Hậu Thổ Tích)**: block_rating +75; defense_pct +20 | Effect **Layered Earth (Hậu Thổ Tích)**: Each hit you block raises your defence by 3 % until the fight ends, cap +30. Closes: your evade counts nothing. | **CLOSES (Downside):** your evade counts nothing
  - **KEYSTONE `3838` Immovable Mountain (Bất Động Sơn)**: attack_pct +22.5 [slow]; khi_huyet_pct +25; block_rating +25; resist_pct +312 [physical] | Effect **Immovable Mountain (Bất Động Sơn)**: Slowed Time and timer delays never land on you. Closes: art speed modifiers do nothing for you. | **CLOSES (Downside):** art speed modifiers do nothing
  - **KEYSTONE `3839` Earth Vein Tap (Địa Mạch Dẫn)**: formation_power_pct +25; linh_luc_regen_inc_pct +31.2 | Effect **Earth Vein Tap (Địa Mạch Dẫn)**: While your own formation stands, linh lực regeneration +50 % increased; with none, none. Closes: no linh lực regeneration while no formation of yours stands. | **CLOSES (Downside):** no linh lực regeneration while no formation of yours stands
  - **KEYSTONE `9009` Mountain's Weight (Sơn Nhạc Trọng)**: khi_huyet_pct +50; attack_pct +30 [tho] | Effect **Mountain's Weight (Sơn Nhạc Trọng)**: Your hits deal L5 +4 for each 10 % of maximum health you hold above the foe's, cap +32. Closes: art speed -20 %. | **CLOSES (Downside):** art speed −20 % (`art_speed_pct` −20)
  - **KEYSTONE `9010` Earthen Armour (Thổ Giáp)**: body_shield_pct +58.8; defense_pct +20 | Effect **Earthen Armour (Thổ Giáp)**: After 3 s without being hit, your body shield refills 10 % a pulse. Closes: maximum linh lực -20 %. | **CLOSES (Downside):** maximum linh lực −20 % (`linh_luc_pct` −20)
  - `notable 3461` **Mountain Hollow (Sơn Cốc)**: khi_huyet_pct +6.6; resist_pct +125 [physical]
  - `notable 4141` **Serpent Spear (Xà Mâu)**: attack_pct +6 [kim]; accuracy_pct +8
  - `notable 723` **Metal Marrow (Kim Tủy)**: can_cot +1.33; attack_pct +6 [kim]
- **The Way:** canonical=`tho` · facet=`Bất Động Sơn (Unmoving Mountain) / Địa Mạch (Deep Veins)` · unlocked=`tho` · scripted=`none`
  - **Way `tho` (Thổ Đạo — Bất Động Sơn):** Earth — Unmoving Mountain. Gravity health-scaled Force, mountain block, timer-delaying quakes, Dust Wall stacks, and Deep Roots. (theme_stats: `attack_pct, block_rating, body_shield_pct, defense_pct, health_regen_pct, khi_huyet_pct, resist_pct, resist_pen_pct, stack_duration_pct, stack_effect_pct, timer_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `67432.4` (Global Rank `#7`, Realm Pct `92.5%`, vs Realm Median `1.171x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`14` · mechanic_arts=`12` · roles=`companion_summon, counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, convert, counters, debuff, effects, empower, guards, heal, hp_cost, qi_restore, shield, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`earth` (4 layers) · enabler_layers=`4` · coherence=`100.0%` (`19` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Earth · 4-layer synergy · 12 mechanic arts (9 roles) · 100% coherent · 92% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_set_or_keystone_apex` (gear): Complete Artifact Set (full_sets >=1) OR Apex Keystone Web (keystones >=3 & tree.targets >=10) [full_sets=0/1 (active=0), ks=5/3 & targets=8/10]

---

## #14 — Thái Lê Tuyết (蔡梨雪) [`thai_le_tuyet`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 2) · Age 440y · Sex `F` · Tier `A` · CL `8` / BL `8`
- **Name Gloss:** Snow like pear blossom
- **Sect / Rank / Role:** Lê Hoa Am (chinh/minor; Hermitage of the Pear Blossom) | Rank: tong_chu | Role: Abbess of Lê Hoa Am since 1020; keeper of the seal on Hoắc Hàn Quang's cave
- **Wants:** To answer the Hall of Cold Law at Hòe Âm without opening the mountain, and to finish teaching Ứng Lê Âm the Sealed Cold Sutra before she rides down.
- **Secret:** She has written two answers for the Hall and signed neither. One swears the gate is barred to men, which is a lie. The other names the sword above the gate and the master the mountain does not speak of. In 1150 she turned the Tiêu boy away because the first thing he asked her was where the cold light was.
- **Authored Build Thesis (`build_note`):** The abbess of the pear-blossom hermitage: a bell, a seal and a moonlit sword.
- **Traits:** `personality`: Compassionate: healing_pct +4.8; mission_income_pct -3.4; Reclusive: stealth +1.6; travel_speed_pct -8; Calm: qi_deviation_pct -2.4; status_resist_pct -6 | `calling`: Teacher: healing_pct +2.4; cultivation_speed_pct -0.5 | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Unshaken (T2): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +12; tam_ma_resist_pct +6) | `path`: Frost-veined: Ice has entered the meridians; cold to the touch, slow to bleed, slow to warm to anyone. (attack_pct +5 [cold]; dan_doc_resist_pct +6; mi_luc -3); Buddha's path: Cultivates by vows, abstinence and merit; slow to anger, terrible when roused. (tam_ma_resist_pct +8; healing_pct +4) | `lifestyle`: Born teacher: Cannot see talent without wanting to shape it. (cultivation_speed_pct +1) | `health`: Waning years: Near the end of their lifespan; desperate for a breakthrough or a legacy. (khi_huyet_pct -6)

### 2. Stats & Foundation
- **Archetype:** `kiem_tu` · **Root Elements:** thuy:74 · **Variant Roots:** bang:76
- **Thiên Phú (6 stats):** ngo_tinh:74, can_cot:56, than_hon:70, khi_van:54, dao_tam:82, mi_luc:60
- **Skills:** tran_phap:5

### 3. Techniques & Unlocked Combat Arts
- **MAIN `winter-toll-canon`** — Winter Toll Canon (Đông Toán Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: linh_luc_pct +12; stack_duration_pct +12; stack_effect_pct +6; art_cost_pct -9 [seal]; art_speed_pct +6 [seal]; attack_pct +3 [cold] | Unlocks: `rime-lock-seal, deep-winter-form, black-ice-glaze, shatter-palm`
- **AUX_1 `sealed-cold-sutra`** — Sealed Cold Sutra (Phong Hàn Kinh) (Tier 2, Layer 10/12) | Passives/Bonuses: tam_ma_resist_pct +12; defense_pct +10; ward_efficiency_pct +10; status_duration_pct +15 [curse]; stack_duration_pct +16 [bang, debuff]; status_resist_pct +8; art_cost_pct -5 [seal] | Unlocks: `lay-the-seal, sit-against-the-door`
- **AUX_2 `pear-blossom-snow-sword`** — Pear Blossom Snow Sword (Lê Hoa Tuyết Kiếm) (Tier 1, Layer 9/9) | Passives/Bonuses: attack_pct +8; crit_chance_pct +5 [sword]; art_speed_pct +8 [sword]; stack_effect_pct +10 [bang, debuff]; attack_pct +5 [physical]; evade_pct +2 | Unlocks: `eighth-month-snow, one-branch-of-pear`
- **Unlocked Combat Arts (9 total):**
  - `rime-lock-seal` (Rime-Lock Seal (Sương Tỏa Ấn), from `tech:winter-toll-canon`) — `elem/ice` tags=[cold,seal,toll] cd=5s cost=0.04 c_art=1.1 | Mechs: steps(2); statuses=[heavy_breath(4s)]; counters=[frost]; triggers=[hit_landed,art_fired]
    - *Rule:* A seal strike that reads your Ice stacks on the foe: each full 10 adds a Heavy Breath curse (their art costs up 25 %, two at most). Fired again with 10 Ice stacks, a cursed foe or two arts of its canon this pulse it locks harder and delays their slowest art; a third firing with 15 Ice stacks on the foe and either two Heavy Breath or a Shatter Palm within 3 s eats 10 stacks and delays every art.
  - `deep-winter-form` (Deep Winter Form (Thâm Đông Thế), from `tech:winter-toll-canon`) — `elem/ice` tags=[cold,stance,form] cd=4s cost=0.03 c_art=0 | Mechs: empower(1); states=[deep-winter]; counters=[frost]; triggers=[art_fired,hit_landed,pulse,empowered]
    - *Rule:* Firing it enters or leaves the Deep Winter: inside you cast 20 % slower and resist 20 points more, every hit you land (basic attacks too) lays 2 Ice stacks for 8 s, and you gain a Frost each pulse. Leaving with 5 Frost, 15 Ice stacks on the foe or half health or less is a thaw break: one big cold hit and 10 more Ice stacks.
  - `black-ice-glaze` (Black Ice Glaze (Huyền Băng Ấn), from `tech:winter-toll-canon`) — `elem/ice` tags=[cold,seal,glaze] cd=7s cost=0.04 c_art=1.3 | Mechs: triggers=[art_fired]
    - *Rule:* Hits and glazes the foe in black ice. Your next art, of any kind, lands on a brittle foe: Exposed (their resistances down 100), 8 Ice stacks for 6 s and a cold free hit. Glaze twice and two arts are blessed.
  - `shatter-palm` (Shatter Palm (Toái Băng Chưởng), from `tech:winter-toll-canon`) — `elem/ice` tags=[cold,palm,shatter,heavy] cd=5s cost=0.05 c_art=1.5 | Mechs: debuff=3stk/6s; empower(2); counters=[frost]; triggers=[art_fired]
    - *Rule:* A heavy cold palm that lays 3 Ice stacks for 6 s. With 10 Ice stacks on the foe and 2 Frost it shatters them all: a big hit and a cold free hit for every stack eaten; against Slowed Time, a foe at 30 % health or less, or from the Deep Winter form it shatters 5 stacks for a smaller hit.
  - `lay-the-seal` (Lay the Seal (Hạ Ấn), from `tech:sealed-cold-sutra`) — `elem/ice` tags=[cold,seal] cd=5s cost=0.04 c_art=1.2 | Mechs: statuses=[slowed_time(4s)]; counters=[seal_hold,seal_count,sit_door]; triggers=[art_fired,art_fired,art_fired,always,hit_landed,hit_landed]
    - *Rule:* Strikes with a cold seal that slows the foe (1 Slowed Time for 4 s), delays its next ready art by 1 s, and holds a seal for 6 s (7 initial seal_hold -> 6 pulses after pulse-start decay; 9 pulses when Sit Against the Door is active, never shortening a longer extended hold) during which the foe's hits deal less damage (dampen_taken 12). The fourth seal that lands stills all the foe's arts for a breath (stop_clock 1 s).
  - `sit-against-the-door` (Sit Against the Door (Tọa Môn), from `tech:sealed-cold-sutra`) — `elem/ice` tags=[cold,ward,stance] cd=7s cost=0.03 c_art=0 | Mechs: counters=[sit_door]; triggers=[art_fired,pulse,always,always]
    - *Rule:* Sits against the door for 6 s (7 initial sit_door -> 6 pulses after pulse-start decay, leaving Deep Winter intact): raises and regenerates your stance ward (4 % of maximum health on cast, +2 % per second while sitting), strengthens your drain ward by 15 %, and makes curses and seals you lay last 30 % longer (+3 s on Lay the Seal's seal_hold).
  - `eighth-month-snow` (Eighth-Month Snow (Bát Nguyệt Tuyết), from `tech:pear-blossom-snow-sword`) — `elem/ice` tags=[cold,sword,field] cd=6s cost=0.03 c_art=0 | Mechs: counters=[petal_field]; triggers=[art_fired,pulse,always,always]
    - *Rule:* Scatters a drift of frost petals for 4 s (5 initial petal_field -> 4 pulses after pulse-start decay, leaving Deep Winter intact) and lays 1 Ice stack for 6 s. While the drift hangs, you evade 4 pp more and cast 8 % faster, and each second the foe presses (own.foe_pressed, foe.pressing, or foe.since_act <= 1 s) it gains 1 Ice stack for 6 s.
  - `one-branch-of-pear` (One Branch of Pear (Nhất Chi Lê), from `tech:pear-blossom-snow-sword`) — `phys/metal` tags=[physical,sword,pierce] cd=4s cost=0.04 c_art=2 | Mechs: empower(1)
    - *Rule:* A single thrust dealing Physical Metal damage. Against a foe carrying 5 or more Ice stacks, it hits 30 % harder, bypasses half of ward shields (bypass 0.5), and ignores 120 resistance points.
  - `ice-moon-stills-tide` (Moon Stills the Tide (Nguyệt Đình Triều), from `item:ice-moonrime-sword`) — `elem/ice` tags=[cold,sword,artifact] cd=5s cost=0.04 c_art=1.1 | Mechs: debuff=2stk/8s; steps(1); statuses=[slowed_time(3s)]
    - *Rule:* Counts as a Stilled Hour Sutra art. A cold sword stroke that lays 2 Ice stacks for 8 s and 1 Slowed Time. With 10 Ice stacks on the foe, and either 2 Slowed Time or two Sutra arts fired this pulse, the moon stills the tide: it eats 6 stacks, hits three and a half times as hard, delays the foe's slowest art by 0.5 s and lays a further Slowed Time for 5 s.

### 4. Gear & Artifact Sets
- **Named `ice-moonrime-sword`** — Moonrime Flying Sword (Nguyệt Sương Phi Kiếm) (G4, base `phi_kiem`, el `bang`, fam `ice`) [holder=An elder of a northern sword sect at Core Formation or above; otherwise Lost in a snow-buried sword tomb(other)] | Mods: attack_pct +22 [cold]; art_speed_pct +14 [cold]; stack_duration_pct +30 [bang, debuff]; pierce_pct +10; linh_luc_pct +10
- **Named `lh-bolt-ice-bell`** — Bell of the Frozen Bolt (Ngưng Lôi Chung) (G4, base `chuong`, el `bang`, fam `ice`) [unique, holder=thai_le_tuyet(MATCH)] | Mods: stack_effect_pct +24 [bang, debuff]; status_duration_pct +15; than_thuc_pct +6; soul_res_pct +30
  - *Item Effect* **Toll of the Frozen Bolt**: Bell of the Frozen Bolt (authored wish a1): every fifth Winter Toll Canon art you cast rings the bell: the foe gains 2 Ice stacks (8 s), and its clock stops for 0.5 s so arts coming ready in that half-second wait until it ends.
- **Named `lh-snow-veil-robe`** — Snow Veil Robe (Tuyết Sa Đạo Bào) (G3, base `dao_bao`, el `bang`, fam `ice`) [unique, holder=thai_le_tuyet(MATCH)] | Mods: khi_huyet_pct +10; resist_pct +120 [cold]; linh_luc_regen_inc_pct +12; status_resist_pct +15
- **Artifact Sets (Active & Partial):**
  - **Pear-Blossom Vigil (Lê Hoa Thủ Tịch)** (`lh-pear-blossom-vigil`, 3/3 — COMPLETE) | Equipped: `lh-bolt-ice-bell, lh-snow-veil-robe, ice-moonrime-sword`
    - *Unlocked (2pc):* stack_duration_pct +15 [bang, debuff]; linh_luc_pct +6
    - *Unlocked (3pc):* none | Effect **Until It Stops Wanting (Chí Bất Dục Chiến)**: Pear-Blossom Vigil, full set (3 pieces): each Winter Toll Canon art you cast while the foe is held by your Frost Seal (seal_hold, Heavy Breath, or Slowed Time) makes the seal hold last 1 s longer, and reduces damage the foe deals by 5 % (dampen_taken 5.26) for 10 s; the tolls stack with no ceiling, and each fades on its own.
    - *Set Story:* The abbess's three for the sit against the seal: the bell cast from the frozen tribulation's ice, the robe, and the Moonrime sword (the catalogue's ice-moonrime-sword, which carries no set field of its own). Thái wears all three; in 1202 she means to walk to the cave in them with the nun she chooses.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `bang` · **Targets (7):** 1 keystones, 6 notables
  - **KEYSTONE `9001` Frost Seal (Băng Phong)**: stack_effect_pct +150 [bang, debuff]; resist_pen_pct +300 [cold] | Effect **Frost Seal (Băng Phong)**: Your Ice stacks on the foe stop falling off once it holds 10 or more. Closes: Fire arts you slot deal 50 % less. | **CLOSES (Downside):** arts of Fire (Hỏa) you slot deal 50 % less
  - `notable 768` **Frost Seed (Sương Chủng)**: attack_pct +8 [bang]; stack_effect_pct +20 [bang, debuff]
  - `notable 4272` **Crossguard (Kiếm Cách)**: crit_chance_pct +6 [sword]; block_rating +10
  - `notable 5437` **Ice Ring Seal (Băng Hoàn Ấn)**: stack_effect_pct +20 [bang, debuff]; attack_pct +8 [bang]
  - `notable 5203` **Frost Bloom (Sương Hoa)**: stack_duration_pct +25 [bang, debuff]; attack_pct +8 [bang]
  - `notable 5202` **Snow Lotus (Tuyết Liên)**: stack_duration_pct +31.2 [bang, debuff]; stack_effect_pct +15 [bang, debuff]
  - `notable 4912` **Black Abyss (Huyền Uyên)**: linh_luc_pct +5; linh_luc_regen_inc_pct +3.7
- **The Way:** canonical=`tran_seal` · facet=`Phong Thuật (Seal Arts) / Lao Ngục (Prison)` · unlocked=`tran_seal` · scripted=`none`
  - **Way `tran_seal` (Trấn Đạo — Trấn Thiên):** Sealing — Suppressing Heaven. Lockout-free Silence chains, qi-spending suppression, beast binding, inescapable prisons, and coiled Self-Seal release. (theme_stats: `attack_pct, defense_pct, formation_power_pct, khi_huyet_pct, resist_pen_pct, status_duration_pct, status_resist_pct, than_thuc_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `40719.7` (Global Rank `#88`, Realm Pct `77.8%`, vs Realm Median `1.151x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`9` · mechanic_arts=`9` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike` · distinct_mechanics=`counters, debuff, effects, empower, states, statuses, steps`
- **Synergy & Coherence:** focal=`ice` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`26` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Ice · 5-layer synergy · 9 mechanic arts (7 roles) · 100% coherent · 78% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_detailed_thesis` (foundation): Detailed build thesis (note >=80 chars) [note=77/80 chars]

---

## #15 — Khuất Định Cương (屈定綱) [`khuat_dinh_cuong`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 2) · Age 505y · Sex `M` · Tier `B` · CL `7` / BL `8`
- **Name Gloss:** Fixes the guiding cord of the law
- **Sect / Rank / Role:** Thiên Xu Tông (trung/great; Sect of the Heavenly Pivot) | Rank: truong_lao | Role: Chief Stele Guardian of Giới Bi Phong; senior elder of Thiên Cơ Hall overseeing all 129 Compact boundary steles
- **Wants:** To re-attune every weathered boundary stele before the southern and eastern borders begin drifting again.
- **Secret:** He knows Thiện Thừa Củ is redrawing kink-patch plates in secret and has quietly delayed the autumn stele inspection to give his junior time to finish them properly.
- **Authored Build Thesis (`build_note`):** Chief boundary-stele master: locks down battlefields with overlapping Earth-Metal array plates.
- **Traits:** `personality`: Diligent: mission_income_pct +3.4; healing_taken_pct -4.8; Cautious: evade_pct +1.6; khi_huyet_pct -4; Stubborn: status_resist_pct +6; escape_pct -2.4 | `calling`: Formation master: formation_power_pct +1.2; escape_pct -1.2 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Deep (T2): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +12; soul_res_pct +6); Quick-minded (T1): Comprehension (ngộ tính) gift. (ngo_tinh +6) | `path`: Array mind: Sees the world as lines and nodes; lays arrays without thinking. (formation_power_pct +8); Array-bound: Bound to a sect's great array as its keeper; strong inside it, weak far from it. (formation_power_pct +10; travel_speed_pct -6) | `lifestyle`: Chronicler: Keeps records of the world's affairs; knows every lineage. (than_thuc_pct +2)

### 2. Stats & Foundation
- **Archetype:** `tran_su` · **Root Elements:** tho:86, kim:74 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:86, can_cot:74, than_hon:82, khi_van:60, dao_tam:84, mi_luc:54
- **Skills:** tran_phap:8

### 3. Techniques & Unlocked Combat Arts
- **MAIN `heavenly-pivot-true-canon`** — Heavenly Pivot True Canon (Thiên Xu Chân Kinh) (Tier 3, Layer 13/15) | Passives/Bonuses: defense_pct +12; than_thuc_pct +12; tam_ma_resist_pct +10; stack_effect_pct +16 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; attack_pct +8 [kim]; damage_more +3 [kim]; linh_luc_regen_inc_pct +16 | Unlocks: `the-pivot-does-not-turn, mountain-stance, weigh-the-heart, north-star-writ, stone-warden-call`
  - *Tech Effect* **The Pole Draws from the Vein (Xu Cực Dẫn Mạch)**: Heavenly Pivot True Canon, a passive art from layer 4 (authored wish d8): while you are Composed, you regain 0.2 % of your maximum linh lực each second for every 3 Earth stacks (Weights) on the foe, rounded down, with no cap.
- **AUX_1 `boundary-stele-array-canon`** — Boundary Stele Array Canon (Giới Bi Trận Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: defense_pct +10; than_thuc_pct +10; stack_effect_pct +10 [tho, debuff]; stack_duration_pct +12 [tho, debuff]; status_duration_pct +10 [curse]; art_cost_pct -8 [formation] | Unlocks: `plant-the-stele, no-crossing-the-line, bastion-reprisal`
- **AUX_2 `star-lake-mirror`** — Mirror of the Star-Fallen Lake (Tinh Lạc Kính Quyết) (Tier 2, Layer 12/12) | Passives/Bonuses: than_thuc_pct +12; tam_ma_resist_pct +10; evade_pct +4; soul_res_pct +10; than_thuc_pct +4; status_duration_pct +10 [curse]; linh_luc_regen_inc_pct +3 | Unlocks: `read-the-water, the-star-goes-out`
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
  - `plant-the-stele` (Plant the Stele (Lập Bi), from `tech:boundary-stele-array-canon`) — `elem/earth` tags=[earth,formation,stele] cd=3s cost=0.03 c_art=0 | Mechs: counters=[stele,stele_long,true_line]; guards(1); triggers=[art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,art_fired,always,always,pulse]
    - *Rule:* Gains a Stele charge for 12 s (a self-counter charge with its own timer: no spatial fight). Each Stele planted while others are held costs half again the linh lực of the one before (1.5 times its cost with one held, 2.25 with two, 3.375 with three, and so on; from the sixth held on, 11.4 times), so it is planted only with a fifth of your linh lực in hand. Each Stele held makes your ward hold 8 % more. While you hold two or more, each second the foe gains 1 Earth stack for 8 s and 1 Slowed Time for 2 s (the boundary line it cannot cross unfelt).
  - `no-crossing-the-line` (No Crossing the Line (Bất Việt Giới), from `tech:boundary-stele-array-canon`) — `elem/earth` tags=[earth,formation,seal] cd=8s cost=0.04 c_art=0 | Mechs: counters=[lines]; guards(1); triggers=[art_fired,pulse]
    - *Rule:* Fired only while you hold two or more Stele charges: it lights the lines between them for 6 s. In each second of that window in which the foe acts (fires a damaging or movement art, or evades) while you still hold two or more Stele charges, the foe gains 1 Slowed Time for 3 s and 3 Earth stacks for 8 s.
  - `bastion-reprisal` (Bastion Reprisal (Bích Lũy Báo), from `tech:boundary-stele-array-canon`) — `elem/earth` tags=[earth,ward,bulwark] cd=9s cost=0.06 c_art=2.2 | Mechs: empower(2); counters=[strata]; triggers=[art_fired,shield_broken]
    - *Rule:* Raises a body shield of 12 % of your health; whenever a body shield of yours breaks it bursts into a free Physical hit of 2.5, 6 Earth stacks on the foe and 2 Strata. If the wall still stands (10 % of health) or you hold Mountain Stance the slam hits 3 times as hard, and spending 8 of your Earth stacks makes it a further 2.5 times.
  - `read-the-water` (Read the Water (Độc Thủy), from `tech:star-lake-mirror`) — `elem/earth` tags=[earth,ward] cd=8s cost=0.04 c_art=0 | Mechs: counters=[read_water,water_crit]; triggers=[art_fired,pulse,was_hit,evaded,always,crit]
    - *Rule:* Reads the Dipper in the lake for 4 s: you gain 25 pp evasion and 40 % live ward strength, and after any foe strike you evade or take within the window, your next hit is a certain crit.
  - `the-star-goes-out` (The Star Goes Out (Tinh Diệt), from `tech:star-lake-mirror`) — `elem/metal` tags=[metal,seal,curse] cd=9s cost=0.05 c_art=1.9 | Mechs: debuff=2stk/8s; statuses=[exposed(s)]; triggers=[art_fired]
    - *Rule:* Names the foe's star and dims it: a Metal seal strike that strips up to 3 stacks from the foe's largest buff pile, lays Exposed for 3 s, lays 2 Metal stacks (8 s) and lays 2 long Earth stacks (12 s, lowering accuracy to model lowered fight luck).
  - `metal-earthbind-drop` (Earthbind Drop (Phược Địa Trầm), from `item:metal-earthbind-anchor`) — `phys/metal` tags=[metal,artifact,heavy,anchor] cd=3s cost=0.03 c_art=1.6 | Mechs: triggers=[hit_landed]
    - *Rule:* A hooked anchor dropped on the foe: a Physical hit that lays 2 Earth debuff stacks for 8 s.
- **Equipped Wards:**
  - `metal-tortoise-scale-shell` (Tortoise-Scale Shell (Quy Lân Xác), from `metal-tortoise-scale-armour`) (payload=phys:105, model=cast)

### 4. Gear & Artifact Sets
- **Named `general-five-phase-flag`** — Five-Phase Flag (Ngũ Hành Kỳ) (G3, base `ky`, el `-`, fam `general`) | Mods: attack_pct +10 [art]; stack_effect_pct +12; stack_duration_pct +15; than_thuc_pct +4; linh_luc_pct +6; element_affinity_pct +3
  - *Item Effect* **Wheel in the Flag (Ngũ Hành Tụ Kỳ)**: Your arts deal 5 % more for each element whose buff stacks you hold, up to five elements.
- **Named `metal-tortoise-scale-armour`** — Tortoise-Scale Armour (Quy Lân Giáp) (G3, base `giap`, el `kim`, fam `metal`) | Mods: khi_huyet_pct +20; defense_pct +10; resist_pct +120 [physical]; block_rating +15; health_regen_inc_pct +20
  - *Item Effect* **Iron Skin Renewed**: When you fire an art with a Physical part, your body shield regains 2 % of maximum health, once a pulse.
- **Named `metal-earthbind-anchor`** — Earthbind Anchor (Phược Địa Mao) (G3, base `mao`, el `kim`, fam `metal`) | Mods: attack_pct +16 [physical]; stack_duration_pct +30 [tho, debuff]; stack_effect_pct +20 [tho, debuff]; khi_huyet_pct +10; block_rating +10
- **Artifact Sets:** none

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `tho` · **Targets (7):** 2 keystones, 5 notables
  - **KEYSTONE `8999` Layered Earth (Hậu Thổ Tích)**: block_rating +75; defense_pct +20 | Effect **Layered Earth (Hậu Thổ Tích)**: Each hit you block raises your defence by 3 % until the fight ends, cap +30. Closes: your evade counts nothing. | **CLOSES (Downside):** your evade counts nothing
  - **KEYSTONE `3839` Earth Vein Tap (Địa Mạch Dẫn)**: formation_power_pct +25; linh_luc_regen_inc_pct +31.2 | Effect **Earth Vein Tap (Địa Mạch Dẫn)**: While your own formation stands, linh lực regeneration +50 % increased; with none, none. Closes: no linh lực regeneration while no formation of yours stands. | **CLOSES (Downside):** no linh lực regeneration while no formation of yours stands
  - `notable 3461` **Mountain Hollow (Sơn Cốc)**: khi_huyet_pct +6.6; resist_pct +125 [physical]
  - `notable 4141` **Serpent Spear (Xà Mâu)**: attack_pct +6 [kim]; accuracy_pct +8
  - `notable 723` **Metal Marrow (Kim Tủy)**: can_cot +1.33; attack_pct +6 [kim]
  - `notable 3214` **Array Flag (Trận Kỳ)**: formation_power_pct +4; than_thuc_pct +3
  - `notable 3236` **Array Gate (Trận Môn)**: attack_pct +6 [formation]; art_speed_pct +10 [formation]
- **The Way:** canonical=`tran_array` · facet=`Biên Trận (Boundary Arrays) / Định Giới (Fixed Borders)` · unlocked=`tran_array` · scripted=`none`
  - **Way `tran_array` (Trận Đạo — Phong Thủy):** Arrays — Wind and Water. Linked dual formations, spirit-vein tapping, Talisman Sleeve barrages, reserved Ward Arrays, and Home Ground fortresses. (theme_stats: `attack_pct, cultivation_speed_pct, defense_pct, formation_power_pct, formation_upkeep_pct, health_regen_pct, herb_growth_pct, linh_luc_pct, linh_luc_regen_pct, resist_pct, talisman_ink_pct, talisman_power_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `60455.0` (Global Rank `#18`, Realm Pct `67.5%`, vs Realm Median `1.050x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`12` · mechanic_arts=`11` · roles=`companion_summon, counter_state, debuff_status, defense_guard, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, counters, debuff, effects, empower, guards, qi_restore, shield, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`earth` (4 layers) · enabler_layers=`4` · coherence=`100.0%` (`17` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Earth · 4-layer synergy · 11 mechanic arts (8 roles) · 100% coherent · 68% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_set_or_keystone_apex` (gear): Complete Artifact Set (full_sets >=1) OR Apex Keystone Web (keystones >=3 & tree.targets >=10) [full_sets=0/1 (active=0), ks=2/3 & targets=7/10]

---

## #16 — Diệp Tố Quyên (葉素絹) [`diep_to_quyen`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 2) · Age 340y · Sex `F` · Tier `A` · CL `6` / BL `8`
- **Name Gloss:** Plain silk, the scroll before the painting
- **Sect / Rank / Role:** Nhàn Vân Quán (trung/minor; Abbey of the Idle Clouds) | Rank: tong_chu | Role: A founder (905) and head of Nhàn Vân Quán; paints the sky the pool holds, one cloud a day
- **Wants:** To finish the painting Kha left half-done at the pool's edge, the sky of the morning in 705 when Cô Phàm's fleet sailed, and to see that no one after her tries to.
- **Secret:** In 1062 she painted the morning of 705 out of the pool for Đoạn, using the founder's art. In the reflected sky the fleet did not sink. Its sails went into a fog bank west of Tịch Chiếu Đảo that is on no chart and was not there the day before. She burned the painting and has told no one, because the founder died painting that sky and because she thinks the fog is still there.
- **Authored Build Thesis (`build_note`):** The idle cloud: never hurried, very hard to wear down.
- **Traits:** `personality`: Content: tam_ma_resist_pct +1.6; cultivation_speed_pct -1; Reclusive: stealth +1.6; travel_speed_pct -8; Patient: cultivation_speed_pct +1; travel_speed_pct -8 | `calling`: Talisman maker: than_thuc_pct +0.9; evade_pct -0.8 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Merchant's child: Raised behind a counter; counts in their sleep. (mission_income_pct +8) | `talent`: Deep (T2): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +12; soul_res_pct +6) | `path`: Long-secluded: Spent decades in closed-door cultivation; deep, out of date, awkward. (cultivation_speed_pct +4; mi_luc -4) | `lifestyle`: Calligrapher: Writes a hand that holds intent; talismans come easy. (than_thuc_pct +3)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** thuy:72, moc:58 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:78, can_cot:44, than_hon:74, khi_van:52, dao_tam:80, mi_luc:58
- **Skills:** phu_luc:8, tran_phap:3

### 3. Techniques & Unlocked Combat Arts
- **MAIN `idle-cloud-reflection-canon`** — Idle Cloud Reflection Canon (Nhàn Vân Đàm Ảnh Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: linh_luc_pct +10; linh_luc_regen_inc_pct +8; stack_effect_pct +10 [thuy, buff]; stack_duration_pct +12 [thuy, buff]; ward_efficiency_pct +4 | Unlocks: `cloud-in-the-pool, upside-down-sky, deep-lake-stance`
- **AUX_1 `old-reflection-art`** — Painting the Old Reflection (Họa Cựu Ảnh Pháp) (Tier 2, Layer 8/12) | Passives/Bonuses: than_thuc_pct +10; tam_ma_resist_pct +10; ward_efficiency_pct +8; linh_luc_regen_inc_pct +8; healing_pct +10; status_resist_pct +10 | Unlocks: `ink-sediment, sky-of-a-moment-ago`
- **AUX_2 `living-scroll-art`** — Living Scroll Art (Hoạt Quyển Thuật) (Tier 1, Layer 9/9) | Passives/Bonuses: khi_huyet_pct +10; stack_duration_pct +14 [moc, debuff]; stack_effect_pct +12 [moc, debuff]; status_duration_pct +10 [curse]; art_cost_pct -6 [thuy]; health_regen_inc_pct +14 | Unlocks: `door-guardian, ink-rain`
- **Unlocked Combat Arts (7 total):**
  - `cloud-in-the-pool` (Cloud in the Pool (Đàm Trung Vân), from `tech:idle-cloud-reflection-canon`) — `elem/water` tags=[water,summon,ward,echo] cd=7s cost=0.05 c_art=0 | Mechs: counters=[double_t,double_up,double_echo]; triggers=[art_fired,art_fired,art_fired,pulse,pulse,shield_broken]
    - *Rule:* Paints a reflection-double for 8 s (a Cold brush-echo companion striking every 2 s, 1 decoy, and a 6 % max-HP double ward); while it stands, it copies your next two arts at half strength (echoing any damaging art at 50 % and adding 1 Water buff stack for 8 s). Recast before it fades and it holds 2 s longer, refreshes its two copies and adds 1 decoy. The double falls when its timer runs out or its ward breaks.
  - `upside-down-sky` (Upside-Down Sky (Đảo Thiên), from `tech:idle-cloud-reflection-canon`) — `elem/water` tags=[water,cleanse,ward] cd=8s cost=0.04 c_art=0 | Mechs: counters=[double_up,upside_down_t]; guards(1); triggers=[art_fired,pulse]
    - *Rule:* Requires a standing reflection-double. Turns the reflection over for 3 s: you and your double trade places (1 decoy, +100 status resistance for 3 s), and on cast and each pulse for 3 s you shed 1 curse and 2 debuff stacks onto the double.
  - `deep-lake-stance` (Deep Lake Stance (Thâm Hồ Thế), from `tech:idle-cloud-reflection-canon`) — `elem/water` tags=[water,stance,form] cd=3s cost=0.03 c_art=0 | Mechs: empower(1); states=[deep-lake]; counters=[tide]; triggers=[art_fired,pulse]
    - *Rule:* Firing it enters or leaves the Deep Lake: inside you regenerate and heal faster, gain a Water stack and a Tide every pulse, and deal 30 % less damage. Leaving the lake with 6 Water stacks, 4 Tide or half health or less lets it flow out: one big hit, a free hit per Water stack spent, and a 5 % heal.
  - `ink-sediment` (Ink Sediment (Mặc Trầm), from `tech:old-reflection-art`) — `elem/water` tags=[water,stance,ward] cd=4s cost=0.03 c_art=0 | Mechs: counters=[sediment_on,stillness,double_up]; guards(1); triggers=[art_fired,pulse,pulse,pulse]
    - *Rule:* A held stillness overlay (kept in a self-counter so it sits beside Deep Lake Stance without replacing it). Each second you stay Composed you gain 1 layer of Stillness (uncapped); while your reflection-double stands, each layer adds 0.4 % of your maximum health per second to the double's ward. All layers fall away when you are no longer Composed.
  - `sky-of-a-moment-ago` (The Sky of a Moment Ago (Tiền Khắc Thiên), from `tech:old-reflection-art`) — `elem/water` tags=[water,heal,slow,costly] cd=10s cost=0.08 c_art=0 | Mechs: counters=[hits_6s,rewind_used]; guards(3); hp_cost=0.05; triggers=[was_hit,tick_taken,art_fired,art_fired,always,always]
    - *Rule:* Slow, costly rewind (10 s cooldown, 5 % max-HP cost; fires only after taking real health loss in the last 6 s). Strips up to 10 stacks from the foe's two largest buff piles and lays Leaking Ward for 3 s, regains 3 % of max health per foe hit or tick taken in the last 6 s (proxy for exact 6 s HP lost, as lost_last returns raw points), and permanently lowers your maximum healable health by 5 % for the rest of the fight.
  - `door-guardian` (Door Guardian (Môn Thần Quyển), from `tech:living-scroll-art`) — `elem/wood` tags=[wood,summon,ward] cd=10s cost=0.05 c_art=0 | Mechs: counters=[guardian_hits,guardian_lock]; guards(1); triggers=[art_fired,decoy_struck,decoy_struck]
    - *Rule:* Unrolls a painted guardian for 10 s: a Wood (Chaos) companion striking every 1.5 s that takes 3 foe hits as decoys; once it has absorbed 3 hits it returns into the scroll and cannot be called again for 20 s.
  - `ink-rain` (Ink Rain (Mặc Vũ), from `tech:living-scroll-art`) — `elem/wood` tags=[wood,field,poison,slow] cd=7s cost=0.04 c_art=0 | Mechs: counters=[ink_rain_t]; triggers=[art_fired,pulse]
    - *Rule:* Shakes the wet scroll into a timed Field of ink drops for 4 s (tracked by self-counter so it never overwrites Deep Lake Stance): on cast and each pulse while it lasts, the foe takes 1 Slowed Time stack (2 s) and 1 Wood debuff stack (8 s).

### 4. Gear & Artifact Sets
- **Named `nv-plain-silk-scroll`** — Plain Silk Scroll (Tố Quyên Quyển) (G4, base `ky`, el `thuy`, fam `water`) [unique, holder=diep_to_quyen(MATCH)] | Mods: stack_effect_pct +20 [thuy, buff]; linh_luc_regen_inc_pct +20; linh_luc_pct +10; ward_efficiency_pct +3; than_thuc_pct +5
  - *Item Effect* **The Scroll Before the Painting**: Plain Silk Scroll (Tố Quyên Quyển): while your reflection-double stands (double_up == 1), each pulse your stance ward loses a tenth of its peak when above half peak and gains 3 % of your maximum health, while the blank scroll records the growing ward (scroll_ward, decaying 10 % each pulse). When the double is gone and no set hands the ward over, the scroll is blank again.
- **Named `nv-cloud-washing-brush`** — Cloud-Washing Brush (Tẩy Vân Bút) (G3, base `cham`, el `thuy`, fam `water`) [unique, holder=diep_to_quyen(MATCH)] | Mods: attack_pct +16 [thuy]; art_speed_pct +10 [thuy]; stack_duration_pct +20 [moc, debuff]; linh_luc_pct +8
- **Named `nv-one-cloud-robe`** — Robe of One Cloud a Day (Nhất Nhật Nhất Vân Bào) (G3, base `dao_bao`, el `thuy`, fam `water`) [unique, holder=diep_to_quyen(MATCH)] | Mods: linh_luc_pct +10; defense_pct +8; linh_luc_regen_inc_pct +12; khi_huyet_pct +6
- **Artifact Sets (Active & Partial):**
  - **The Idle Cloud (Nhàn Vân Tam Bảo)** (`nv-idle-cloud`, 3/3 — COMPLETE) | Equipped: `nv-plain-silk-scroll, nv-cloud-washing-brush, nv-one-cloud-robe`
    - *Unlocked (2pc):* linh_luc_pct +6; stack_effect_pct +6 [thuy, buff]
    - *Unlocked (3pc):* none | Effect **Paint It Back (Họa Hồi)**: The Idle Cloud (Nhàn Vân Tam Bảo), full set (3 pieces): when your reflection-double falls (by timeout or ward break), the Plain Silk Scroll keeps the ward it grew (scroll_ward) and gives it to you as a stance ward; and the first time each fight your health falls to half or below, you regain 4 % + 3.5 % per hit taken in the last 3 s of your max health and 4 % + 4 % per art fired in the last 3 s of your max linh lực.
    - *Set Story:* Her own silk, her master's brush and her own robe. Diệp Tố Quyên holds all three. The founder's half sky is not a piece, and she will not let anyone make it one.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `thuy` · **Targets (8):** 1 keystones, 7 notables
  - **KEYSTONE `5508` Still Water (Tĩnh Thủy)**: linh_luc_pct +30; linh_luc_regen_pct +0.87 | Effect **Still Water (Tĩnh Thủy)**: Linh lực lost to a full pool restores health at half that amount. Closes (tree keystone): healing taken from every other source -50 %. | **CLOSES (Downside):** healing taken from other sources -50 %
  - `notable 4820` **Pale Ink (Đạm Mặc)**: soul_res_pct +6.6; breakthrough_chance +0.8
  - `notable 4943` **Still Pond (Tĩnh Đường)**: soul_res_pct +6.6; breakthrough_chance +0.8
  - `notable 4947` **Mirror Lake (Kính Hồ)**: soul_res_pct +6.6; evade_pct +2.6 | Effect **Reflection (Phản Chiếu)**: After you evade, your next art deals L5 +15, once per evade.
  - `notable 4940` **Reflected Moon (Thủy Nguyệt)**: ngo_tinh +0.8; evade_pct +2.6
  - `notable 4909` **Dark Water (Hắc Thủy)**: linh_luc_pct +4; linh_luc_regen_pct +0.17
  - `notable 4912` **Black Abyss (Huyền Uyên)**: linh_luc_pct +5; linh_luc_regen_inc_pct +3.7
  - `notable 5186` **Paper Puppets (Chỉ Nhân)**: companion_power_pct +10; companion_health_pct +15
- **The Way:** canonical=`hoa_paint` · facet=`Sơn Thủy (Landscape) / Chân Dung (Portrait)` · unlocked=`hoa_paint` · scripted=`none`
  - **Way `hoa_paint` (Họa Đạo — Thi Họa):** Painting — Poetry and Painting. Ink-painted companions, unrolled landscape grounds, stat-copying portraits, cyclic brushstroke combos, and living scrolls. (theme_stats: `art_cost_pct, art_speed_pct, attack_pct, companion_power_pct, crit_chance_pct, crit_damage_pct, defense_pct, formation_power_pct, ngo_tinh, soul_res_pct, than_thuc_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `35661.5` (Global Rank `#139`, Realm Pct `52.0%`, vs Realm Median `1.008x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`7` · mechanic_arts=`7` · roles=`companion_summon, counter_state, debuff_status, defense_guard, setup_combo, special_rule, sustain_cleanse` · distinct_mechanics=`buff, cleanse, counters, debuff, effects, empower, guards, heal, hp_cost, qi_restore, states, statuses, summon`
- **Synergy & Coherence:** focal=`water` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`11` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Water · 5-layer synergy · 7 mechanic arts (7 roles) · 100% coherent · 52% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_detailed_thesis` (foundation): Detailed build thesis (note >=80 chars) [note=54/80 chars]

---

## #17 — Thẩm Bắc Thần (沈北辰) [`tham_bac_than`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 2) · Age 720y · Sex `M` · Tier `A` · CL `8` / BL `8`
- **Name Gloss:** Bắc thần is the pole star that keeps its place while the stars bow to it (Luận Ngữ)
- **Sect / Rank / Role:** Củng Tinh Quán (trung/minor; Abbey of the Bowing Stars) | Rank: tong_chu | Role: Head of Củng Tinh Quán since 560, formations and star divination; keeper of the armillary Tuyền Cơ Nghi
- **Wants:** To have the new ring found at a dusk winding and the Rudder written into the book as the abbey's oldest knowledge, not its newest shame; and to be heeded once before he dies.
- **Secret:** Úc Tri Vi (uc_tri_vi) showed him in 650 that Khuy Thiên's star near the pole is real, and he kept it out of the book for 550 years rather than correct the founder's sky and the Pivot's. Since Luân Hải Yến's (luan_hai_yen) sea chart came east he has been recutting the armillary at night: a new inner ring with the star on it and 650 cut on its rim in the old hand, turned by day by Phan Khắc Luân (phan_khac_luan) as a spare. In 1188, on the night Doãn Ngọc Hành held the Bắc Thần Ấn and the Weight in one hand (N-thien_xu-09), the Pole Star went out in the lake. He saw it in the mirror and told no one, because the omen is about the Pivot itself.
- **Authored Build Thesis (`build_note`):** The star-reader of Củng Tinh: the finest formation master alive, who reads heaven's secrets before every choice.
- **Traits:** `personality`: Patient: cultivation_speed_pct +1; travel_speed_pct -8; Devout: cultivation_speed_pct +1; mission_income_pct -3.4; Deceitful: stealth +1.6; tam_ma_resist_pct -1.6 | `calling`: Formation master: formation_power_pct +1.2; escape_pct -1.2 | `fate_given`: Spirit-eyed: than_hon +2.66; world_price: soul-devouring hunts against them ×1.5 | `upbringing`: Temple-raised: Grew up in a monastery or shrine; rites and fasting are second nature. (tam_ma_resist_pct +6) | `talent`: Vast-souled (T3): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +20; soul_res_pct +12; than_thuc_pct +6); Brilliant (T2): Comprehension (ngộ tính) gift. (ngo_tinh +12; cultivation_speed_pct +3) | `path`: Array mind: Sees the world as lines and nodes; lays arrays without thinking. (formation_power_pct +8); Long-secluded: Spent decades in closed-door cultivation; deep, out of date, awkward. (cultivation_speed_pct +4; mi_luc -4) | `lifestyle`: Chronicler: Keeps records of the world's affairs; knows every lineage. (than_thuc_pct +2) | `coping`: Cold detachment: Copes by feeling nothing at all; people notice. (tam_ma_resist_pct +4; mi_luc -5)

### 2. Stats & Foundation
- **Archetype:** `tran_su` · **Root Elements:** tho:82, kim:62, hoa:32 · **Variant Roots:** quang:44
- **Thiên Phú (6 stats):** ngo_tinh:84, can_cot:52, than_hon:82, khi_van:64, dao_tam:80, mi_luc:54
- **Skills:** tran_phap:9

### 3. Techniques & Unlocked Combat Arts
- **MAIN `bowing-stars-canon`** — Bowing Stars Canon (Củng Tinh Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: defense_pct +10; linh_luc_pct +12; stack_effect_pct +14 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; status_duration_pct +12 [curse]; linh_luc_regen_inc_pct +10; attack_pct +6 [tho] | Unlocks: `the-stars-bow, fixed-pole`
- **AUX_1 `star-lake-mirror`** — Mirror of the Star-Fallen Lake (Tinh Lạc Kính Quyết) (Tier 2, Layer 10/12) | Passives/Bonuses: than_thuc_pct +12; tam_ma_resist_pct +10; evade_pct +4; soul_res_pct +10; than_thuc_pct +4; status_duration_pct +10 [curse]; linh_luc_regen_inc_pct +3 | Unlocks: `read-the-water, the-star-goes-out`
- **AUX_2 `armillary-array-canon`** — Armillary Array Canon (Tuyền Cơ Trận Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: than_thuc_pct +8; stack_duration_pct +15 [tho, debuff]; art_cost_pct -6 [formation]; attack_pct +5 [tho]; ward_efficiency_pct +5 | Unlocks: `ring-of-the-hour, the-handle-turns`
  - *Tech Effect* **The Twelve Hours (Thập Nhị Thời)**: Armillary Array Canon, passive art from layer 4 (authored wish d16): the armillary counts the fight in hours of 5 s, and each ring belongs to the hour it was laid. A ring deals 30 % more within its own hour. When rings of three different hours stand at once, the armillary turns: every ring is refreshed (Earth stacks refreshed and a fresh 12 s ring pulse joins), and each further hour beyond two adds 6 % more damage and 1 Slowed Time stack on the foe each second.
- **Unlocked Combat Arts (7 total):**
  - `the-stars-bow` (The Stars Bow (Chúng Tinh Củng), from `tech:bowing-stars-canon`) — `elem/earth` tags=[earth,formation,stance] cd=8s cost=0.04 c_art=0 | Mechs: states=[stars-bow,armillary-ring]; counters=[stars_bow]; triggers=[art_fired,art_fired,pulse,pulse,pulse,pulse]
    - *Rule:* Raises a slow field around you for 8 s (keeps Composed; counts as a Field). While it holds, the foe's soonest art waits 0.3 s (on rising and every 3 s), and each second the foe gains 1 Earth stack (8 s) and 1 Slowed Time stack (2 s).
  - `fixed-pole` (Fixed Pole (Định Cực), from `tech:bowing-stars-canon`) — `elem/earth` tags=[earth,heavy] cd=7s cost=0.04 c_art=2.3 | Mechs: debuff=2stk/8s; empower(1); counters=[pole_ready]; triggers=[pulse,pulse,evaded,art_fired,always,always]
    - *Rule:* A heavy Earth blow that lays 2 Earth stacks for 8 s. After 3 s Composed, your Earth arts deal more damage (L5 +25 and Fixed Pole hits half again as hard) and you gain 25 % timer resistance; it resets when you stop being Composed.
  - `read-the-water` (Read the Water (Độc Thủy), from `tech:star-lake-mirror`) — `elem/earth` tags=[earth,ward] cd=8s cost=0.04 c_art=0 | Mechs: counters=[read_water,water_crit]; triggers=[art_fired,pulse,was_hit,evaded,always,crit]
    - *Rule:* Reads the Dipper in the lake for 4 s: you gain 25 pp evasion and 40 % live ward strength, and after any foe strike you evade or take within the window, your next hit is a certain crit.
  - `the-star-goes-out` (The Star Goes Out (Tinh Diệt), from `tech:star-lake-mirror`) — `elem/metal` tags=[metal,seal,curse] cd=9s cost=0.05 c_art=1.9 | Mechs: debuff=2stk/8s; statuses=[exposed(s)]; triggers=[art_fired]
    - *Rule:* Names the foe's star and dims it: a Metal seal strike that strips up to 3 stacks from the foe's largest buff pile, lays Exposed for 3 s, lays 2 Metal stacks (8 s) and lays 2 long Earth stacks (12 s, lowering accuracy to model lowered fight luck).
  - `ring-of-the-hour` (Ring of the Hour (Thời Hoàn), from `tech:armillary-array-canon`) — `elem/earth` tags=[earth,formation,seal] cd=5s cost=0.05 c_art=0 | Mechs: states=[armillary-ring,stars-bow]; counters=[ring]; triggers=[art_fired,art_fired,always,always,pulse,pulse]
    - *Rule:* Lays a ring array for 14 s (a Field and a ring charge in the current 5 s hour): you take 8 % less damage and the ring strikes for 0.4 Earth (Physical) damage each second. A second ring laid while the first stands doubles both (16 % less damage taken and two rings striking).
  - `the-handle-turns` (The Handle Turns (Bính Chuyển), from `tech:armillary-array-canon`) — `elem/earth` tags=[earth,formation] cd=6s cost=0.04 c_art=0 | Mechs: counters=[ring,stars_bow]; guards(1); triggers=[art_fired,art_fired,art_fired]
    - *Rule:* Rotates your laid arrays (requires a ring or The Stars Bow up): adds a ring in the current hour if a ring stands, resets The Stars Bow to 8 s if up, refreshes your Earth stacks on the foe, lays 1 Earth stack and delays the foe's soonest art by 0.3 s.
  - `earth-mountain-presses-sky` (Mountain Presses the Sky (Sơn Áp Thiên), from `item:earth-mountain-pressing-seal`) — `elem/earth` tags=[earth,seal,artifact,heavy,slow] cd=8s cost=0.06 c_art=2.6 | Mechs: debuff=4stk/6s; steps(1)
    - *Rule:* Counts as a Deep Vein Scripture art. A slow heavy Earth seal that lays 4 Earth stacks for 6 s. With 10 Earth stacks on the foe, and either three deep-vein arts fired in 8 s or the foe Slowed 3 deep, it presses the mountain down: spends 10 stacks for a hit 4.2 times as hard that Sunders and adds 2 Slowed Time.

### 4. Gear & Artifact Sets
- **Named `earth-mountain-pressing-seal`** — Mountain-Pressing Seal (Áp Sơn Ấn) (G4, base `an`, el `tho`, fam `earth`) [holder=An elder of an Earth sect at Nascent Soul; otherwise Lost beneath a collapsed mountain pass(other)] | Mods: attack_pct +22 [tho]; stack_effect_pct +36 [tho, debuff]; stack_duration_pct +40 [tho, debuff]; status_duration_pct +18; than_thuc_pct +3; linh_luc_pct +3
- **Named `ct-star-lake-mirror`** — Mirror of the Star-Fallen Lake (Tinh Lạc Kính) (G4, base `kinh`, el `tho`, fam `earth`) [unique, holder=tham_bac_than(MATCH)] | Mods: than_thuc_pct +8; stack_effect_pct +30 [tho, debuff]; status_duration_pct +15; khi_van +1; ward_efficiency_pct +12
  - *Item Effect* **Seen in the Water**: Mirror of the Star-Fallen Lake: at the start of a fight you see the first art the foe will use. The first time the foe uses it (the first foe art that lands), you ward it fully (restore all health lost to it) and mark the foe for The Field Turns.
- **Named `ct-dipper-array-flag`** — Flag of the Turning Dipper (Chuyển Đẩu Trận Kỳ) (G4, base `ky`, el `tho`, fam `earth`) [unique, holder=tham_bac_than(MATCH)] | Mods: stack_effect_pct +30 [tho, debuff]; stack_duration_pct +30 [tho, debuff]; than_thuc_pct +6; khi_huyet_pct +10
- **Artifact Sets (Active & Partial):**
  - **Pole Star Court (Bắc Thần Tinh Đình)** (`ct-pole-star-court`, 2/2 — COMPLETE) | Equipped: `ct-star-lake-mirror, ct-dipper-array-flag`
    - *Unlocked (2pc):* stack_effect_pct +12 [tho, debuff]; than_thuc_pct +4 | Effect **The Field Turns (Tinh Chuyển)**: Pole Star Court, full set (2 pieces): while your array field is up and you are Composed, every 4 s the foe gains one Earth stack and its soonest art waits 0.3 s. A foe whose first art the Mirror warded fully takes double damage from your next array art (next formation firing empowers formation and ring strikes for 6 s).
    - *Set Story:* The lake mirror of 160 and the flag the head made for himself in 560, the year he took the abbey's centre. Whole in his hands for six centuries; the Mountain-Pressing Seal presses what the field has gathered.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `tho` · **Targets (8):** 1 keystones, 7 notables
  - **KEYSTONE `3839` Earth Vein Tap (Địa Mạch Dẫn)**: formation_power_pct +25; linh_luc_regen_inc_pct +31.2 | Effect **Earth Vein Tap (Địa Mạch Dẫn)**: While your own formation stands, linh lực regeneration +50 % increased; with none, none. Closes: no linh lực regeneration while no formation of yours stands. | **CLOSES (Downside):** no linh lực regeneration while no formation of yours stands
  - `notable 3357` **Heavy as a Mountain (Trọng Như Sơn)**: attack_pct +6 [slow]; khi_huyet_pct +6.6
  - `notable 3151` **Array Foundation (Trận Cơ)**: formation_power_pct +4; than_thuc_pct +3
  - `notable 3131` **Gazing Peak (Vọng Nhạc)**: than_thuc_pct +3; formation_power_pct +4
  - `notable 3740` **Falling Star (Lạc Tinh)**: attack_pct +6 [slow]; ward_bill_pct +8
  - `notable 3736` **Heavy Star (Trọng Tinh)**: resist_pen_pct +50; crit_damage_pct +15 [tho]
  - `notable 3019` **Formation Within a Formation (Trận Trung Trận)**: formation_power_pct +2
  - `notable 6977` **Reading Heaven's Secrets (Thiên Cơ Diễn Toán)**: ngo_tinh +0.4
- **The Way:** canonical=`tinh` · facet=`Tinh Trận (Star Arrays) / Bắc Đẩu (the Dipper)` · unlocked=`tinh` · scripted=`none`
  - **Way `tinh` (Tinh Đạo — Tinh Hà):** Stars — River of Stars. Carried sky formations that hold in ambushes, seven-hit Falling Star meteors, anti-evade starlight precision, and Dipper navigation. (theme_stats: `accuracy_pct, art_speed_pct, attack_pct, co_duyen_pct, crit_chance_pct, crit_damage_pct, defense_pct, escape_pct, formation_power_pct, status_resist_pct, than_thuc_pct, travel_speed_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `57456.1` (Global Rank `#27`, Realm Pct `45.0%`, vs Realm Median `0.998x`) · combat_proven=`True` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`7` · mechanic_arts=`7` · roles=`companion_summon, counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`counters, debuff, effects, empower, guards, heal, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`earth` (5 layers) · enabler_layers=`5` · coherence=`100.0%` (`18` matched / `0` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Earth · 5-layer synergy · 7 mechanic arts (9 roles) · 100% coherent · 45% realm Elo
- **Next Build Level Gaps (blocking BL9):** `lv9_combat_strong` (tactics): Strong combat payoff (realm_elo_pct >=65% OR elo_vs_median >=1.00 OR global_rank <=5) [realm_pct=45%, vs_med=0.998x, global=#27]

---

## #18 — Châu Phi Vân (周飛雲) [`chau_phi_van`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 1) · Age 270y · Sex `F` · Tier `A` · CL `7` / BL `8`
- **Name Gloss:** Flying clouds (Vương Bột: họa đống triêu phi Nam Phố vân)
- **Sect / Rank / Role:** Nam Phố Đường (chinh/minor; Hall of the Southern Shore) | Rank: tong_chu | Role: Hall-mistress of Nam Phố Đường since 1100; the west's talisman maker
- **Wants:** To meet the lord's war orders without painting another fire talisman, and to paint the whole Painted Beams talisman once, dawn and dusk together, before she dies.
- **Secret:** Every year since 1175 she has sent Lãng Đào's head Giang Cửu Khúc an unsigned bundle of ward talismans for his rebuilt ferries, stamped with no seal. Lạc Hà's enemy's boats sail under her wards. She has also 'lost' four of Lạc Hà's war orders since the Ferry War; her elder Kha Triêu Phi keeps a record of them and has told her that a fifth sends it to the Vassal Hall.
- **Authored Build Thesis (`build_note`):** The hall-mistress of scribes: a devout talisman maker who lays her paper at dawn and waits.
- **Traits:** `personality`: Diligent: mission_income_pct +3.4; healing_taken_pct -4.8; Callous: tam_ma_resist_pct +1.6; healing_pct -4.8; Devout: cultivation_speed_pct +1; mission_income_pct -3.4 | `calling`: Talisman maker: than_thuc_pct +0.9; evade_pct -0.8 | `gained`: Grudge: evade_pct +0.8; tam_ma_resist_pct -0.8; trigger: wronged_by_target | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Deep (T2): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +12; soul_res_pct +6); Steady (T1): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +6) | `lifestyle`: Calligrapher: Writes a hand that holds intent; talismans come easy. (than_thuc_pct +3) | `coping`: Found faith: Copes by turning to a temple's vows. (tam_ma_resist_pct +5)

### 2. Stats & Foundation
- **Archetype:** `tran_su` · **Root Elements:** thuy:76, moc:66 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:76, can_cot:50, than_hon:78, khi_van:58, dao_tam:76, mi_luc:58
- **Skills:** phu_luc:8

### 3. Techniques & Unlocked Combat Arts
- **MAIN `southern-shore-cloud-canon`** — Southern Shore Cloud Canon (Nam Phố Vân Kinh) (Tier 1, Layer 8/9) | Passives/Bonuses: linh_luc_pct +10; attack_pct +6 [talisman]; art_speed_pct +10 [talisman]; status_duration_pct +8; stack_effect_pct +6 [moc, debuff]; linh_luc_regen_inc_pct +4 | Unlocks: `catch-the-morning-cloud, painted-rain, paper-beam`
- **AUX_1 `thorn-and-ink-verses`** — Thorn and Ink Verses (Cức Mặc Thi) (Tier 1, Layer 7/9) | Passives/Bonuses: khi_huyet_pct +10; healing_pct +8; leech_health_pct +15; attack_pct +6 [seal]; basic_speed_pct +12; khi_huyet_pct +2 | Unlocks: `marching-dirge, thorn-lullaby, blood-ink-writ`
- **AUX_2 `painted-beams-dawn-flight`** — Painted Beams, Dawn Flight (Họa Đống Triêu Phi) (Tier 2, Layer 8/12) | Passives/Bonuses: linh_luc_pct +12; than_thuc_pct +10; attack_pct +8 [talisman]; art_speed_pct +8 [talisman]; stack_duration_pct +16 [moc, debuff]; healing_pct +10; linh_luc_regen_inc_pct +6; status_resist_pct +6 | Unlocks: `dawn-flight, dusk-curtain`
- **Unlocked Combat Arts (8 total):**
  - `catch-the-morning-cloud` (Catch the Morning Cloud (Thủ Triêu Vân), from `tech:southern-shore-cloud-canon`) — `elem/wood` tags=[talisman,formation,stance] cd=4s cost=0.04 c_art=0 | Mechs: states=[morning-cloud]; counters=[morning_cloud,laid_talisman]; guards(1); triggers=[art_fired,art_fired,pulse,pulse]
    - *Rule:* Lays a morning-cloud talisman for 10 s (a Field stance when no other stance holds, plus 1 laid talisman charge for 20 s). Each second while it lasts, the foe takes 1 Wood debuff stack for 5 s and you heal 1 % of your health.
  - `painted-rain` (Painted Rain (Họa Vũ), from `tech:southern-shore-cloud-canon`) — `elem/wood` tags=[talisman] cd=5s cost=0.04 c_art=2.2 | Mechs: counters=[laid_talisman]; guards(1); triggers=[always,art_fired,art_fired]
    - *Rule:* Spends every talisman charge you have laid: deals a Wood (Chaos) hit (+5 % more per Wood stack on the foe) plus a 0.70 Chaos burst per laid talisman spent.
  - `paper-beam` (Paper Beam (Chỉ Đống), from `tech:southern-shore-cloud-canon`) — `elem/wood` tags=[talisman,ward] cd=6s cost=0.04 c_art=0 | Mechs: counters=[paper_beam,laid_talisman]; triggers=[art_fired,ward_absorbed]
    - *Rule:* Lays a paper-beam ward talisman (12 % of maximum health as a stance ward, plus 1 laid talisman charge for 20 s). The next hit the ward absorbs heals you for 40 % of the damage soaked.
  - `marching-dirge` (Marching Dirge (Hành Quân Khúc), from `tech:thorn-and-ink-verses`) — `elem/-` tags=[song,stance,form] cd=3s cost=0.03 c_art=0 | Mechs: states=[march]; counters=[measure]; triggers=[pulse,art_fired,art_fired,art_fired]
    - *Rule:* Playing it starts the march: your arts and basic attack run 20 % faster but cost 20 % more, and each pulse adds a Measure. Playing it again ends the march in a finale of one free hit for every Measure, with no limit.
  - `thorn-lullaby` (Thorn Lullaby (Cức Mộng Ru), from `tech:thorn-and-ink-verses`) — `elem/-` tags=[song,heal,soul] cd=6s cost=0.05 c_art=1.8 c_heal=0.6 | Mechs: triggers=[art_fired,heal_restored]
    - *Rule:* Heals you and raises a body shield of 8 % of your health. Every time you are healed, from any source, thorns of the song strike the foe's soul (up to 3 times a pulse).
  - `blood-ink-writ` (Blood-Ink Writ (Huyết Mặc Phù), from `tech:thorn-and-ink-verses`) — `elem/-` tags=[seal,talisman,blood] cd=3s cost=0.03 c_art=0.85 | Mechs: statuses=[withering(4s),stagnation(1s)]; hp_cost=0.03; triggers=[always]
    - *Rule:* Written in your own blood: it costs 8 % of your health on top of its linh lực, and brands the foe with Withering and Stagnation. Every different status on the foe makes your seal arts 4 % stronger, with no limit.
  - `dawn-flight` (Dawn Flight (Triêu Phi), from `tech:painted-beams-dawn-flight`) — `elem/wood` tags=[talisman,formation,stance] cd=5s cost=0.05 c_art=0 | Mechs: states=[dawn-flight]; counters=[dawn_flight,laid_talisman]; guards(1); triggers=[art_fired,art_fired,pulse,pulse]
    - *Rule:* Lays a great cloud talisman for 10 s (a Field stance when no other stance holds, plus 1 laid talisman charge for 20 s). Each second while it lasts, the foe takes 2 Wood debuff stacks for 4 s and 1 stack of Slowed Time for 2 s.
  - `dusk-curtain` (Dusk Curtain (Mộ Quyển), from `tech:painted-beams-dawn-flight`) — `elem/water` tags=[talisman,heal] cd=7s cost=0.05 c_art=1.8 c_heal=0.8 | Mechs: counters=[laid_talisman]; cleanse=1; triggers=[art_fired,art_fired]
    - *Rule:* Rolls up your laid talismans into rain: heals you and cleanses 1 debuff (+2 % health per laid talisman rolled up), deals a Cold hit, and bursts up to 5 Wood stacks on the foe for 0.45 Cold damage per stack consumed.

### 4. Gear & Artifact Sets
- **Named `np-dawn-cloud-brush`** — Dawn Cloud Brush (Triêu Vân Bút) (G3, base `cham`, el `moc`, fam `wood`) [unique, holder=chau_phi_van(MATCH)] | Mods: attack_pct +14 [talisman]; art_speed_pct +10 [talisman]; status_duration_pct +10
- **Named `np-southern-cloud-seal`** — Southern Shore Cloud Seal (Nam Phố Vân Ấn) (G3, base `an`, el `moc`, fam `wood`) [unique, holder=chau_phi_van(MATCH)] | Mods: attack_pct +18 [talisman]; art_speed_pct +10 [talisman]; stack_effect_pct +16 [moc, buff]; linh_luc_pct +10; than_thuc_pct +3
  - *Item Effect* **Dawn Ink**: Southern Shore Cloud Seal: Wood debuff batches your talismans lay in the first 10 s of a fight last 50 % longer, and each Wood debuff batch that expires unspent returns 2 % of your maximum linh lực.
- **Named `np-mulberry-hemp-robe`** — Mulberry-Hemp Robe (Tang Ma Bào) (G3, base `dao_bao`, el `moc`, fam `wood`) [unique, holder=chau_phi_van(MATCH)] | Mods: linh_luc_pct +10; linh_luc_regen_inc_pct +12; stack_effect_pct +14 [moc, debuff]; defense_pct +6
- **Artifact Sets (Active & Partial):**
  - **The Dawn Half (Triêu Phi Bán Bích)** (`np-dawn-half`, 3/3 — COMPLETE) | Equipped: `np-southern-cloud-seal, np-dawn-cloud-brush, np-mulberry-hemp-robe`
    - *Unlocked (2pc):* attack_pct +8 [talisman]; linh_luc_pct +5
    - *Unlocked (3pc):* none | Effect **Paper Laid at Dawn (Triêu Bố)**: The Dawn Half, full set (3 pieces): talismans you lay cost no linh lực up to the engine's 95 % cap until they fire, and for every 10 s a laid talisman stays unspent you gain 1 Dawn Growth: each growth gives your talisman arts 10 % more damage and 1 extra Wood stack on hit (once per firing), and costs 2 % of your maximum linh lực when a talisman fires.
    - *Set Story:* The founder's seal and brush and a robe from home. Châu Phi Vân holds all three; the set pays for paper the way the Talisman-Bearer's Ring did, and the ring stays in her keeping, unworn. The founders' art had two halves; so does the hall's treasure, and the dusk half is Kha's.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `moc` · **Targets (7):** 1 keystones, 6 notables
  - **KEYSTONE `5586` Thousand Talismans (Thiên Phù)**: attack_pct +45 [talisman]; art_speed_pct +50 [talisman] | Effect **Thousand Talismans (Thiên Phù)**: The talismans you draw before a fight cost no stock for their first two uses. Closes: arts that are not talismans deal 30 % less. | **CLOSES (Downside):** arts that are not talismans deal 30 % less; pending: talisman stock +2 once Talismans defines it
  - `notable 5780` **Creeping Vine (Mạn Đằng)**: status_duration_pct +10; attack_pct +8 [moc, over_time]
  - `notable 5782` **Clinging Tendril (Triền Đằng)**: status_duration_pct +10; timer_resist_pct +8
  - `notable 5784` **Binding Vine (Đằng La)**: status_duration_pct +12.5; curse_effect_pct +7.5
  - `notable 6383` **Deep Rot (Hủ Bại)**: stack_effect_pct +16 [moc, debuff]; stack_duration_pct +20 [moc, debuff]
  - `notable 4836` **Ink Stick (Mặc Đĩnh)**: attack_pct +6 [talisman]; art_speed_pct +10 [talisman]
  - `notable 4838` **Endless Talismans (Phù Lục Bất Tận)**: attack_pct +3 [talisman]
- **The Way:** canonical=`an` · facet=`Hộ Ấn (Seal Wards) / Pháp Ấn (Dharma Seals)` · unlocked=`an` · scripted=`none`
  - **Way `an` (Ấn Đạo — Pháp Ấn):** Seals — Dharma Seals. Stacking Seal Marks detonated by heaven seals, tempo curses that bind meridians, rapid finger signs, and marking cast wards. (theme_stats: `art_cost_pct, art_speed_pct, attack_pct, cast_ward_duration_pct, crit_chance_pct, crit_damage_pct, defense_pct, resist_pen_pct, soul_res_pct, status_duration_pct, status_resist_pct, than_thuc_pct, ward_efficiency_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `35378.9` (Global Rank `#143`, Realm Pct `50.0%`, vs Realm Median `1.000x`) · combat_proven=`True` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`8` · mechanic_arts=`8` · roles=`counter_state, debuff_status, defense_guard, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`cleanse, counters, debuff, effects, guards, heal, hp_cost, qi_restore, shield, states, statuses`
- **Synergy & Coherence:** focal=`talisman` (5 layers) · enabler_layers=`5` · coherence=`95.5%` (`21` matched / `1` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Talisman · 5-layer synergy · 8 mechanic arts (7 roles) · 96% coherent · 50% realm Elo
- **Dead Scoped Mods:** `item:np-southern-cloud-seal:stack_effect_pct['moc', 'buff']`
- **Next Build Level Gaps (blocking BL9):** `lv9_combat_strong` (tactics): Strong combat payoff (realm_elo_pct >=65% OR elo_vs_median >=1.00 OR global_rank <=5) [realm_pct=50%, vs_med=1.000x, global=#143]

---

## #19 — Mạnh Dạ Vũ (孟夜雨) [`manh_da_vu`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 2) · Age 500y · Sex `M` · Tier `A` · CL `9` / BL `8`
- **Name Gloss:** Rain in the night
- **Sect / Rank / Role:** Thính Vũ Lâu (ma/great; Tower Where One Listens to the Rain) | Rank: tong_chu | Role: Head of Thính Vũ Lâu; proclaimed the Night Rain Edict and moved the halls onto the thunder ridge
- **Wants:** To see the North Star Compact broken without fighting a war he can lose, and to choose his heir before she chooses herself.
- **Secret:** At Đan Sơn Mạch he ordered Kỷ Vãn Tình's rear guard to hold the pass so the rest could withdraw, knowing the Pivot's arrays would close on it. Mạnh Lưu Ly is her daughter and his. He has told her neither thing.
- **Authored Build Thesis (`build_note`):** Hears the blow, drains the foe and cuts once; the canon's first half only, the Regalia's bolt in place of his own Thunder.
- **Traits:** `personality`: Paranoid: escape_pct +2.4; mi_luc -2.4; Arbitrary: stealth +1.6; tam_ma_resist_pct -1.6; Patient: cultivation_speed_pct +1; travel_speed_pct -8 | `calling`: Schemer: stealth +0.8; mi_luc -1.2 | `gained`: Grieving: cultivation_speed_pct -3.6; trigger: bereaved; Grudge: evade_pct +0.8; tam_ma_resist_pct -0.8; trigger: wronged_by_target | `upbringing`: Servant-born: Born to the sect's servants; rose from sweeping halls. (cultivation_speed_pct +2; escape_pct +2) | `talent`: Vast-souled (T3): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +20; soul_res_pct +12; than_thuc_pct +6) | `path`: Demonic path: Cultivates by blood, souls or stolen qi; strong fast, hunted always. (attack_pct +6; leech_health_pct +3; tam_ma_resist_pct -6) | `lifestyle`: Go player: Plays weiqi; sees ten moves ahead in politics too. (formation_power_pct +3)

### 2. Stats & Foundation
- **Archetype:** `kiem_tu` · **Root Elements:** thuy:86, kim:66 · **Variant Roots:** phong:50
- **Thiên Phú (6 stats):** ngo_tinh:80, can_cot:60, than_hon:84, khi_van:62, dao_tam:70, mi_luc:64
- **Skills:** tran_phap:3

### 3. Techniques & Unlocked Combat Arts
- **MAIN `thunder-in-the-rain-canon`** — Canon of the Thunder Heard in the Rain (Văn Lôi Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: attack_pct +12; linh_luc_pct +14; attack_pct +6 [kim]; attack_pct +6 [loi]; resist_pct +150 [lightning]; can_cot +1.33 | Unlocks: `answering-peal, chain-arc, sundering-wedge, bronze-answers, the-chain-carries-it-down, rain-before-the-peal`
- **AUX_1 `listening-rain-sutra`** — Sutra of Listening to the Rain (Thính Vũ Chân Kinh) (Tier 3, Layer 12/15) | Passives/Bonuses: linh_luc_pct +15; than_thuc_pct +10; tam_ma_resist_pct +12; evade_pct +5; linh_luc_regen_inc_pct +15; attack_pct +5 [kim]; art_speed_pct +5 [kim]; than_thuc_pct +5 | Unlocks: `deep-lake-stance, echo-of-the-dodge, rain-on-the-withered-lotus, the-night-is-long`
- **AUX_2 `hundred-blades-canon`** — Hundred-Blades Canon (Bách Nhận Kinh) (Tier 1, Layer 9/9) | Passives/Bonuses: linh_luc_pct +12; damage_more +3 [kim]; stack_duration_pct +10 [kim]; status_duration_pct +15 [curse]; crit_chance_pct +4 [kim]; art_speed_pct +7 [kim] | Unlocks: `needle-rain, flying-blade-retinue, sundering-wedge`
- **Unlocked Combat Arts (12 total):**
  - `answering-peal` (Answering Peal (Hồi Lôi), from `tech:thunder-in-the-rain-canon`) — `elem/thunder` tags=[lightning,peal,echo] cd=3s cost=0.03 c_art=0.9 | Mechs: empower(1); counters=[peal]; triggers=[crit,status_applied,crit]
    - *Rule:* Each crit, and each time the foe is newly Slowed, adds a Peal that lasts 8 s; at 3 Peals the next crit fires your last art again at 60 % and clears them. The Peal itself hits 3 times as hard with 3 Peals or three arts of its scripture fired in one pulse, and also 3 Thunder stacks on the foe or 2 on you.
  - `chain-arc` (Chain Arc (Liên Hoàn Lôi), from `tech:thunder-in-the-rain-canon`) — `elem/thunder` tags=[lightning,chain,quick] cd=3s cost=0.04 c_art=0.5 | Mechs: steps(2); split=[0.5, 0.5, 0.5, 0.5, 0.5]; triggers=[crit]
    - *Rule:* Strikes five times in a row, each hit rolling its own crit; every crit raises your crit chance by 6 for 3 s, stacking. With 4 Thunder stacks on you or the foe, or Overload Form up, it hits 1.6 times as hard, and the firing after that, with 2 Thunder stacks on you or 4 on the foe and also 3 Peals, 4 Charges or three arts of its scripture fired in one pulse, burns 2 of your Thunder stacks to strike 8 times at 2.5 times the strength.
  - `sundering-wedge` (Sundering Wedge (Liệt Thạch Tiết), from `tech:thunder-in-the-rain-canon`) — `phys/metal` tags=[metal,seal,curse,wedge] cd=5s cost=0.04 c_art=0.45 | Mechs: steps(2); statuses=[sundered(9s)]
    - *Rule:* A Physical hit that lays 2 Sundered (-150 resistance points a stack, up to 3) for 6 s. Fired into a foe already at 2 Sundered, or with another art of this canon fired that pulse, it cracks them open: 2.5 times the force and Exposed for 3 pulses. The firing after that, with the foe at 2 Sundered and either 6 Metal stacks on it or another canon art fired that pulse, breaks up to 12 stacks (each 3 broken a free 0.6 hit) for 4 times the force and Exposed again.
  - `bronze-answers` (Bronze Answers (Đồng Ứng), from `tech:thunder-in-the-rain-canon`) — `phys/metal` tags=[metal,sword,peal,echo] cd=3s cost=0.03 c_art=0.9 | Mechs: empower(1); counters=[peal]; triggers=[crit,hit_landed,crit]
    - *Rule:* Open only to a root that has not formed Thunder. A Metal cut. Each crit, and each counter-cut of Where the Drop Falls, adds a Peal that lasts 8 s; at 3 Peals your next Metal crit fires your last Metal art again at 60 % and clears them. The cut itself hits 3 times as hard with 3 Peals and either 4 Metal stacks on the foe or another art of the canon fired that pulse. The bronze rings, but no bolt comes.
  - `the-chain-carries-it-down` (The Chain Carries It Down (Liên Dẫn Lôi), from `tech:thunder-in-the-rain-canon`) — `elem/thunder` tags=[thunder,lightning,rain,chain] cd=4.5s cost=0.05 c_art=1.4 | Mechs: debuff=1stk/8.0s; counters=[chain_path]; triggers=[hit_landed,hit_landed,always]
    - *Rule:* Open only to a root that has formed Thunder. A Lightning strike (1 Thunder stack, 8 s). After any Metal art lands, the chain path stays open for 2 s: each Lightning art that hits a foe carrying a Metal stack chains a second Lightning bolt (c 0.5), dealing 8 % more damage for each Metal stack on the foe.
  - `rain-before-the-peal` (Rain Before the Peal (Lôi Tiền Vũ), from `tech:thunder-in-the-rain-canon`) — `phys/metal` tags=[metal,sword,thunder,rain,peal] cd=6s cost=0.05 c_art=1 | Mechs: debuff=3stk/8.0s; counters=[gathering_rain,rain_peal_wait]; triggers=[pulse,pulse,art_fired,art_fired,art_fired,pulse]
    - *Rule:* A Metal sword cut (3 Metal stacks, 8 s). Each half-second you stay Composed gives 1 Gathering Rain (2 per pulse); Pressing or casting any non-Metal art loses them all. Your next Metal art spends all Gathering Rain for 8 % more damage each; for a Thunder root, that cut (or this art) also lands a delayed Lightning bolt (c 1.8, 3 Thunder stacks) 2 s later.
  - `deep-lake-stance` (Deep Lake Stance (Thâm Hồ Thế), from `tech:listening-rain-sutra`) — `elem/water` tags=[water,stance,form] cd=3s cost=0.03 c_art=0 | Mechs: empower(1); states=[deep-lake]; counters=[tide]; triggers=[art_fired,pulse]
    - *Rule:* Firing it enters or leaves the Deep Lake: inside you regenerate and heal faster, gain a Water stack and a Tide every pulse, and deal 30 % less damage. Leaving the lake with 6 Water stacks, 4 Tide or half health or less lets it flow out: one big hit, a free hit per Water stack spent, and a 5 % heal.
  - `echo-of-the-dodge` (Echo of the Dodge (Hồi Phong Ảnh), from `tech:listening-rain-sutra`) — `elem/wind` tags=[wind,song,quick] cd=3s cost=0.02 c_art=1.2 | Mechs: empower(1); counters=[echo]; triggers=[evaded,crit,art_fired]
    - *Rule:* Every evade and every crit counts an Echo, with no cap. Firing this art replays your previous art once for each Echo, each at 25 % strength, and spends them. It hits 3.5 times as hard with 3 Echoes and also a Slowed foe or Swallow Stance up.
  - `rain-on-the-withered-lotus` (Rain on the Withered Lotus (Khô Hà Thính Vũ), from `tech:listening-rain-sutra`) — `elem/water` tags=[water,evade] cd=7s cost=0.05 c_art=0 | Mechs: counters=[lotus_listen,heard]; triggers=[art_fired,decoy_struck,evaded,art_fired]
    - *Rule:* For 6 s the holder hears the foe: the next hit from the foe is foreseen and evaded, and each evasion during those 6 s gives a stack of Heard. The holder's next Metal art spends them all, dealing 12 % more damage for each.
  - `the-night-is-long` (The Night Is Long (Dạ Vũ Miên Miên), from `tech:listening-rain-sutra`) — `elem/water` tags=[water,formation] cd=9s cost=0.06 c_art=0 | Mechs: states=[night-rain-field]; counters=[night_rain]; guards(1); triggers=[art_fired,art_fired,pulse,pulse]
    - *Rule:* A lasting field of rain around the holder (10 s): while it is up, the foe casts more slowly (Slowed Time) and regenerates less linh lực (Stagnation), and the holder restores 2 % linh lực each second.
  - `needle-rain` (Needle Rain (Châm Vũ), from `tech:hundred-blades-canon`) — `phys/metal` tags=[metal,needle,split] cd=8s cost=0.05 c_art=0.35 | Mechs: statuses=[bleed(4s)]; split=[0.2, 0.2, 0.2, 0.2, 0.2, 0.2]; triggers=[crit]
    - *Rule:* Throws 6 needles of a fifth of the hit each, and every needle rolls its own crit and lays Bleed. Each crit needle also lays a Metal debuff stack (+1.8 % Physical damage taken) for 8 s.
  - `flying-blade-retinue` (Flying Blade Retinue (Phi Nhận Trận), from `tech:hundred-blades-canon`) — `phys/metal` tags=[metal,sword,summon] cd=9s cost=0.06 c_art=0.6 | Mechs: empower(2); triggers=[art_fired,hit_landed]
    - *Rule:* Sends a flying sword that strikes every 2 s for 12 s; each firing adds another, with no cap on how many fly, and every blade hit lays a Metal debuff stack on the foe for 6 s. With 4 Metal stacks on the foe it breaks up to 12 of them, each 3 broken launching one more blade, and the firing hits 3 times as hard; the same blow lands without breaking if the foe is Sundered twice and you fired another art of this canon within 4 s or hold 8 Metal buff stacks.
- **Equipped Reserve Arts:**
  - `heavens-pulse` (Heaven's Pulse (Thiên Mạch), from `thunder-heartbeat-of-heaven-drum`, reserve=0.2) grants=[art_speed_pct +8 [lightning]; crit_damage_pct +40 [lightning]] — *Rule:* While reserved, your Lightning arts fire 8 % faster and deal 40 % more crit damage.

### 4. Gear & Artifact Sets
- **Named `tvl-tuong-phi-tan`** — Spotted-Bamboo Umbrella (Tương Phi Tán) (G4, base `phi_kiem`, el `thuy`, fam `water`) [unique, holder=manh_da_vu(MATCH)] | Mods: defense_pct +12; evade_pct +8; linh_luc_regen_inc_pct +20; resist_pct +150 [lightning]; status_resist_pct +10
  - *Item Effect* **Under the Umbrella**: Spotted-Bamboo Umbrella: While the umbrella is open, the first Lightning hit each 10 s that would strike you runs off its rim instead, and you gain linh lực equal to a tenth of the damage it would have dealt.
- **Named `tvl-night-rain-seal`** — Seal of the Night Rain Edict (Dạ Vũ Lệnh Ấn) (G4, base `an`, el `kim`, fam `metal`) [unique, holder=manh_da_vu(MATCH)] | Mods: attack_pct +20 [kim]; art_speed_pct +10 [kim]; stack_effect_pct +20 [kim, debuff]; status_duration_pct +12 [curse]; linh_luc_pct +10
- **Named `thunder-heartbeat-of-heaven-drum`** — Heartbeat of Heaven Drum (Thiên Tâm Lôi Cổ) (G4, base `co`, el `loi`, fam `thunder`) [holder=The head of a Thunder sect, kept in its rain-calling hall; otherwise Lost in a drowned thunder temple(other)] | Mods: crit_chance_pct +12 [lightning]; art_speed_pct +12 [lightning]; crit_damage_pct +60 [lightning]; linh_luc_regen_inc_pct +15; linh_luc_pct +8
  - *Item Effect* **Drumbeat (Cổ Tiết)**: Every fourth art you fire in a fight is a guaranteed crit, and each such crit gives you 1 Thunder buff stack. Closes: your other arts have 8 less crit chance. | **Closes:** Your other arts have 8 less crit chance.
- **Artifact Sets (Active & Partial):**
  - **Night Rain Regalia (Dạ Vũ Tam Bảo)** (`tvl-night-rain-regalia`, 2/3 — ACTIVE) | Equipped: `tvl-tuong-phi-tan, tvl-night-rain-seal` | Missing: `tvl-founders-rain-chain`
    - *Unlocked (2pc):* linh_luc_pct +8; evade_pct +4
    - *Locked (3pc):* none | Effect **The Rain Answers**
    - *Set Story:* The founder held all three, and so did Mạnh Dạ Vũ until 1166. When the halls moved to Thần Cổ Phong, the chain stayed on the eaves of the old tower over Tàn Hà Hồ, because nobody would take it down, and Quan Vũ Thanh keeps it there. The Regalia has not been whole since. The head says a chain is not a thing one carries. Mạnh Lưu Ly says a head who cannot take it down is not the founder's heir.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `thuy` · **Targets (7):** 2 keystones, 5 notables
  - **KEYSTONE `9004` Ebb Tide (Triều Rút)**: attack_pct +37.5 [thuy]; art_speed_pct +62.5 [thuy] | Effect **Ebb Tide (Triều Rút)**: The first time in a fight your linh lực falls below 30 %, restore 30 % of it. Closes: maximum linh lực -15 %. | **CLOSES (Downside):** maximum linh lực −15 %
  - **KEYSTONE `9011` Metal Begets Water (Kim Sinh Thủy)**: attack_pct +37.5 [kim]; linh_luc_regen_pct +1.09 | Effect **Metal Begets Water (Kim Sinh Thủy)**: Each hit of a Metal art you land adds one Water buff stack to you. Closes: Wood arts you slot deal 50 % less. | **CLOSES (Downside):** arts of Wood (Mộc) you slot deal 50 % less
  - `notable 5340` **Moonlit Rain (Nguyệt Vũ)**: healing_pct +8; khi_huyet_pct +6.6
  - `notable 5335` **Rain Curtain (Vũ Liêm)**: attack_pct +10 [quick, thuy]; healing_pct +6
  - `notable 5316` **Rain Mirror (Vũ Kính)**: healing_pct +8; breakthrough_chance +0.8
  - `notable 4947` **Mirror Lake (Kính Hồ)**: soul_res_pct +6.6; evade_pct +2.6 | Effect **Reflection (Phản Chiếu)**: After you evade, your next art deals L5 +15, once per evade.
  - `notable 806` **Drifting (Phiêu Bồng)**: travel_speed_pct +13.3; escape_pct +4
- **The Way:** canonical=`am` · facet=`Đêm Sâu (Deep Night) / Ẩn (Hiding)` · unlocked=`am` · scripted=`none`
  - **Way `am` (Ám Đạo — Dạ Hành):** Darkness — Night Walker. First-strike assassination crits, blinding Chaos darkness, escalating deep-night power, and shade-step ambushes. (theme_stats: `accuracy_pct, attack_pct, crit_chance_pct, crit_damage_pct, escape_pct, evade_pct, health_regen_pct, khi_huyet_pct, resist_pen_pct, status_duration_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `57781.8` (Global Rank `#22`, Realm Pct `57.5%`, vs Realm Median `1.003x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`13` · mechanic_arts=`12` · roles=`companion_summon, counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, counters, debuff, effects, empower, guards, heal, qi_restore, reserve, split, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`metal` (5 layers) · enabler_layers=`4` · coherence=`95.0%` (`19` matched / `1` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Metal · 5-layer synergy · 12 mechanic arts (8 roles) · 95% coherent · 57% realm Elo
- **Dead Scoped Mods:** `tree:5335:attack_pct['quick', 'thuy']`
- **Next Build Level Gaps (blocking BL9):** `lv9_set_or_keystone_apex` (gear): Complete Artifact Set (full_sets >=1) OR Apex Keystone Web (keystones >=3 & tree.targets >=10) [full_sets=0/1 (active=1), ks=2/3 & targets=7/10]

---

## #20 — Phan Vật Hoa (潘物華) [`phan_vat_hoa`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 1) · Age 600y · Sex `F` · Tier `A` · CL `8` / BL `8`
- **Name Gloss:** The riches of the land are the treasures of heaven (Vương Bột)
- **Sect / Rank / Role:** Thiên Bảo Trai (trung/minor; Studio of Heaven's Treasures) | Rank: tong_chu | Role: Mistress of Thiên Bảo Trai since 1050 (A185); holds the season auction, the red gold mine and Lạc Hà's debt of 1179
- **Wants:** To own the Lone Duck Ring outright when the loan's term runs out, and with it the key to her lord's treasury. If she must be paid instead, to be paid in people: thirty Lạc Hà contracts that run to 1230, so that her lord's children work her furnace and her floor for a generation after the ring goes home. After that, to be the one house in the west that no sect can afford to quarrel with.
- **Secret:** She is writing the terms of the thirty-contract lot now, and its one condition is a trap: all thirty signed and delivered by this year's autumn auction, a date the fifty-day road to Cựu Hà Viện barely allows, or nothing is struck off and the term runs on to the ring. She has had Tiền Ngũ Phân price Tô Hiểu Chu, the head's blood, highest of the thirty, so that Lạc Hà keeps him on the list and his father has to sign him away; and she lets Tiền sell Hách Ánh Hà her top price, because it is the price she wants Hách to hear. She knows everything about the debt that her lord does not. Kim Vạn Lý has been buying a third of the notes for Trầm Tịch Dương; she sold them to him at a premium and lets him think she does not know whose they are. Tiền sold Hách the name of the surety in 1180; she kept him on, because a steward with a known price is useful. And in 1190 she had her first refiner cut a second key from the ring. Khang Thiên Chùy told her the copy failed. She believes him.
- **Authored Build Thesis (`build_note`):** The treasure-market mistress: a hammer-seal, a bought fate and a pearl grown inside her.
- **Traits:** `personality`: Greedy: mission_income_pct +3.4; tam_ma_resist_pct -1.6; Arrogant: mi_luc +2.4; tam_ma_resist_pct -1.6; Ambitious: cultivation_speed_pct +1; tam_ma_resist_pct -1.6 | `calling`: Merchant: travel_speed_pct +4; tam_ma_resist_pct -0.8 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Merchant's child: Raised behind a counter; counts in their sleep. (mission_income_pct +8) | `talent`: Blessed (T2): Fortune (khí vận) gift; tier 3 overlaps v1 Heaven-favoured and replaces it for new records. (khi_van +12; co_duyen_pct +6) | `path`: Long-secluded: Spent decades in closed-door cultivation; deep, out of date, awkward. (cultivation_speed_pct +4; mi_luc -4) | `lifestyle`: Collector: Hoards rare treasures, manuals or curios; will trade a favour for one. (co_duyen_pct +3) | `coping`: Hoarding: Copes by gathering stones and pills against a disaster that may come. (mission_income_pct +3)

### 2. Stats & Foundation
- **Archetype:** `tran_su` · **Root Elements:** kim:84, tho:66 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:74, can_cot:58, than_hon:76, khi_van:80, dao_tam:62, mi_luc:72
- **Skills:** luyen_khi:8, tran_phap:6

### 3. Techniques & Unlocked Combat Arts
- **MAIN `heaven-treasure-refining-canon`** — Heaven's Treasure Refining Canon (Thiên Bảo Luyện Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: khi_huyet_pct +10; defense_pct +10; attack_pct +6 [kim]; stack_effect_pct +12 [kim, debuff]; stack_duration_pct +14 [kim, debuff]; stack_effect_pct +10 [tho, buff]; attack_pct +6 [artifact]; body_shield_pct +5; linh_luc_regen_inc_pct +6 | Unlocks: `assay-the-ore, crucible-guard, hammer-price`
- **AUX_1 `warm-nurtured-treasure-sutra`** — Warm-Nurtured Treasure Sutra (Ôn Dưỡng Bảo Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: khi_huyet_pct +12; linh_luc_pct +12; attack_pct +10 [artifact]; art_speed_pct +8 [artifact]; stack_duration_pct +15 [kim, debuff]; ward_efficiency_pct +6; health_regen_inc_pct +15 | Unlocks: `the-treasure-answers, pawn-the-pearl`
- **AUX_2 `appraisers-eye`** — Appraiser's Eye (Giám Bảo Nhãn) (Tier 1, Layer 9/9) | Passives/Bonuses: than_thuc_pct +10; crit_chance_pct +5 [kim]; crit_damage_pct +18 [kim]; pierce_pct +6; accuracy_pct +6 | Unlocks: `name-the-flaw, third-price`
- **Unlocked Combat Arts (8 total):**
  - `assay-the-ore` (Assay the Ore (Thí Khoáng), from `tech:heaven-treasure-refining-canon`) — `phys/metal` tags=[metal,artifact,quick] cd=2.5s cost=0.03 c_art=1.5 | Mechs: debuff=2stk/8s; triggers=[hit_landed]
    - *Rule:* A quick Metal Physical strike through your artifact that lays 2 Metal debuff stacks for 8 s; against a foe carrying an Earth stack it lays 1 more.
  - `crucible-guard` (Crucible Guard (Dã Lô Thủ), from `tech:heaven-treasure-refining-canon`) — `phys/earth` tags=[earth,metal,stance,ward,artifact] cd=6.5s cost=0.04 c_art=0 | Mechs: buff=2stk/8s; states=[crucible-guard]; counters=[crucible_t]; guards(1); triggers=[art_fired,was_hit,pulse,pulse]
    - *Rule:* A Composed stance lasting 5 s (+12 block, +40 resistance). Grants 2 Earth buff stacks (8 s) and a body shield of 8 % of your health; while it holds, your artifacts strike back at hits taken (c 0.45 Physical, up to twice a pulse) and lay 1 Earth stack and 1 Metal stack (8 s) on the attacker.
  - `hammer-price` (Hammer Price (Lạc Chùy), from `tech:heaven-treasure-refining-canon`) — `phys/metal` tags=[metal,artifact,heavy] cd=8s cost=0.06 c_art=1.8 | Mechs: counters=[hammer_big,hammer_keep,hammer_stacks]; guards(1); triggers=[art_fired,art_fired,art_fired,art_fired,always,hit_landed,was_evaded,pulse]
    - *Rule:* Consumes all Metal debuff stacks on the foe for a heavy Metal Physical hit (+14 % damage per stack consumed, no cap). At 10 or more Metal stacks consumed, suppresses the foe's artifact edge (1 Sundered for 4 s and Silence on artifact-tagged arts for 3 s).
  - `the-treasure-answers` (The Treasure Answers (Bảo Ứng), from `tech:warm-nurtured-treasure-sutra`) — `phys/metal` tags=[metal,artifact] cd=7s cost=0.03 c_art=0 | Mechs: triggers=[art_fired,art_fired]
    - *Rule:* For 5 s every artifact art you fire strikes with the grown treasure's grade (L3 +35 and +15 % more damage on artifact arts), and Metal debuff stacks you apply last 50 % longer.
  - `pawn-the-pearl` (Pawn the Pearl (Điển Châu), from `tech:warm-nurtured-treasure-sutra`) — `phys/metal` tags=[metal,ward,artifact] cd=3s cost=0.03 c_art=0 | Mechs: counters=[pearl_armed,pearl_cracked,has_grown_pearl]; guards(2); triggers=[art_fired,down,always]
    - *Rule:* Brings the inner treasure forward (6 % body shield and +10 % ward strength for 8 s) and arms it once a fight: a blow that would put you Down is taken by the grown treasure instead, leaving you at 15 % health; it cracks and loses its combat strength (ward_pct -10, L1 -10) for the rest of the fight.
  - `name-the-flaw` (Name the Flaw (Chỉ Hà), from `tech:appraisers-eye`) — `phys/metal` tags=[metal,curse] cd=5s cost=0.03 c_art=1.4 | Mechs: debuff=1stk/8s; triggers=[art_fired]
    - *Rule:* Strikes and marks the foe's flaw (1 Metal stack for 8 s, and for 5 s your hits pierce 20 % of their ward shields, ignore 50 resistance points and deal 12 % more damage).
  - `third-price` (Third Price (Đệ Tam Giá), from `tech:appraisers-eye`) — `phys/metal` tags=[metal] cd=6s cost=0.03 c_art=0 | Mechs: counters=[third_price_hits]; triggers=[art_fired,always,hit_landed]
    - *Rule:* Appraises the foe's strongest guard and lowers its hold for your next 3 art hits: each ignores 120 resistance points and deals 25 % more damage.
  - `general-last-coin-flick` (Last Coin Flick (Tuyệt Tiền Kích), from `item:general-heaven-purchasing-coin`) — `phys/-` tags=[artifact,quick,kim] cd=2.5s cost=0.03 c_art=2 | Mechs: steps(1)
    - *Rule:* A flicked coin: a quick Physical hit. With 40 % of your health gone it is the last coin in the purse, and flies four times as hard.

### 4. Gear & Artifact Sets
- **Named `general-heaven-purchasing-coin`** — Heaven-Purchasing Coin (Mãi Thiên Tiền) (G4, base `tien_tieu`, el `-`, fam `general`) [holder=A Nascent Soul merchant-cultivator who deals in spirit stones; otherwise Lost in a buried merchant vault(other)] | Mods: attack_pct +24 [art]; crit_chance_pct +5; crit_damage_pct +30; art_speed_pct +10; khi_van +1
  - *Item Effect* **Bought Fate (Mãi Mệnh)**: Once a fight, a roll that goes against you (a crit you take, an evade that fails, an escape that fails) goes your way instead. Closes: each flip burns 5 % of carried spirit stones. | **Closes:** Each flip burns spirit stones worth 5 % of the spirit stones you carry; with none carried it does nothing.
- **Named `tb-land-riches-seal`** — Seal of the Land's Riches (Vật Hoa Ấn) (G4, base `an`, el `kim`, fam `metal`) [unique, holder=phan_vat_hoa(MATCH)] | Mods: attack_pct +22 [kim]; stack_effect_pct +30 [kim, debuff]; stack_duration_pct +30 [kim, debuff]; than_thuc_pct +4; linh_luc_pct +6
  - *Item Effect* **Sold**: Seal of the Land's Riches: when Hammer Price spends 10 or more Metal stacks on a foe, the seal strikes the foe's ward as well: the foe loses 25 % of its maximum linh lực and you gain a stance ward of 25 % of your maximum health.
- **Named `tb-grown-red-pearl`** — The Grown Red Pearl (Ôn Dưỡng Xích Châu) (G4, base `ngoc_boi`, el `kim`, fam `metal`) [unique, holder=phan_vat_hoa(MATCH)] | Mods: khi_huyet_pct +15; than_thuc_pct +8; defense_pct +10; stack_effect_pct +24 [kim, buff]; cultivation_speed_pct +2
  - *Item Effect* **Grown, Not Made**: The Grown Red Pearl: cannot be stolen, sold or broken out of combat. Once a fight, a blow that would put you Down is taken by the pearl instead (leaving you at 15 % health); it cracks for the rest of the fight and loses its combat modifiers (ward_pct -10, L1 -10, Metal buff stack_dur -24). Skipped while Going Once, Going Twice spends the Seal's stance ward instead.
- **Artifact Sets (Active & Partial):**
  - **Hammer, Pearl and Coin (Chùy Châu Tiền)** (`tb-hammer-pearl-eye`, 3/3 — COMPLETE) | Equipped: `tb-land-riches-seal, tb-grown-red-pearl, general-heaven-purchasing-coin`
    - *Unlocked (2pc):* stack_effect_pct +12 [kim, debuff]; defense_pct +5
    - *Unlocked (3pc):* none | Effect **Going Once, Going Twice (Nhất Phách Nhị Phách)**: Hammer, Pearl and Coin, full set: when Hammer Price spends 10 or more Metal stacks, you keep a third of them on the foe; Bought Fate pays 4 % of max health from the Seal's stance ward while it holds and may flip a second crit taken per fight by spending another 4 %; and while you still hold that stance ward at Down, a killing blow spends the stance ward instead of cracking the Pearl.
    - *Set Story:* The auction's seal, the pearl grown in her and the coin that buys fate. Phan Vật Hoa holds all three. The coin is a catalogue piece (general-heaven-purchasing-coin) with no set field of its own; this set names it as the third piece, and her master's Mirror of the Third Price stays in her keeping, unworn. A set that cannot be sold is the studio's only joke.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `kim` · **Targets (8):** 1 keystones, 7 notables
  - **KEYSTONE `9012` Hundred Refinements (Bách Luyện)**: artifact_power_pct +23; crit_damage_pct +66.6 | Effect **Hundred Refinements (Bách Luyện)**: Half your artifact power also counts as attack. Closes: art speed -20 %. | **CLOSES (Downside):** art speed −20 % (`art_speed_pct` −20)
  - `notable 3860` **Spirit Coin (Linh Tiền)**: refining_success +2; co_duyen_pct +13.3
  - `notable 4085` **Bronze Spade (Đồng Sạn)**: refining_success +2; artifact_power_pct +3
  - `notable 4071` **Silver Ingot (Ngân Đĩnh)**: artifact_power_pct +3; refining_success +2
  - `notable 4074` **Treasury Seal (Khố Ấn)**: artifact_power_pct +3; artifact_defense_pct +6.6
  - `notable 4423` **Nurtured Treasure (Ôn Dưỡng)**: artifact_power_pct +3; element_affinity_pct +4.6
  - `notable 4463` **Treasure Nurtured Within (Dưỡng Bảo Nội Thể)**: refining_success +1
  - `notable 4296` **Buried Vault (Kim Tàng Khố)**: co_duyen_pct +16.6; breakthrough_chance +0.6
- **The Way:** canonical=`ky_craft` · facet=`Giám Bảo (Appraisal: True Price)` · unlocked=`ky_craft` · scripted=`none`
  - **Way `ky_craft` (Kỹ Đạo — Thiên Công):** Craft — Heaven's Craftsmanship. Self-made gear premiums, talisman ink mastery, puppet crafting, fast folding arrays, and spirit stones as fuel. (theme_stats: `artifact_attack_pct, artifact_defense_pct, artifact_power_pct, co_duyen_pct, defense_pct, formation_power_pct, formation_upkeep_pct, khi_van, mission_income_pct, refine_grade_chance, refining_success, talisman_ink_pct, talisman_keep_pct, talisman_success, than_thuc_cost_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `56619.4` (Global Rank `#31`, Realm Pct `37.5%`, vs Realm Median `0.983x`) · combat_proven=`True` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`8` · mechanic_arts=`8` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, counters, debuff, effects, guards, heal, shield, states, statuses, steps`
- **Synergy & Coherence:** focal=`metal` (5 layers) · enabler_layers=`5` · coherence=`93.8%` (`15` matched / `1` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Metal · 5-layer synergy · 8 mechanic arts (8 roles) · 94% coherent · 38% realm Elo
- **Dead Scoped Mods:** `item:tb-grown-red-pearl:stack_effect_pct['kim', 'buff']`
- **Next Build Level Gaps (blocking BL9):** `lv9_combat_strong` (tactics): Strong combat payoff (realm_elo_pct >=65% OR elo_vs_median >=1.00 OR global_rank <=5) [realm_pct=38%, vs_med=0.983x, global=#31]

---

## #21 — Nghê Hồng Đậu (倪紅豆) [`nghe_hong_dau`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 2) · Age 400y · Sex `F` · Tier `A` · CL `6` / BL `8`
- **Name Gloss:** The red bean of longing (Vương Duy)
- **Sect / Rank / Role:** Hồng Đậu Trang (ma/minor; Manor of the Red Beans) | Rank: tong_chu | Role: Mistress of Hồng Đậu Trang since 910: poisons and charms behind a gracious door (ma đạo); holder of Phi Hồng
- **Wants:** Tàn Hồng, the other sword. With both she could call herself heir of Lạc Anh Phái, and with that name claim the forest that the Pivot gave the Tower in 620.
- **Secret:** Her daughter's father is Ô Thiềm Tử, and he has never been told. And the guests who stay too long are not dead: they tend the beans in the back garden, under the charm of the second cup.
- **Authored Build Thesis (`build_note`):** The red-bean mistress: charming at the door and pure poison behind it; the sword at her side is half asleep.
- **Traits:** `personality`: Deceitful: stealth +1.6; tam_ma_resist_pct -1.6; Gregarious: travel_speed_pct +8; stealth -1.6; Vengeful: escape_pct +2.4; tam_ma_resist_pct -1.6 | `calling`: Schemer: stealth +0.8; mi_luc -1.2 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Merchant's child: Raised behind a counter; counts in their sleep. (mission_income_pct +8) | `talent`: Peerless (T3): Charm (mị lực) gift. (mi_luc +20) | `path`: Poison-proofed: Ate poisons for years to build a tolerance; poison is their tool too. (dan_doc_resist_pct +12; status_resist_pct +4) | `lifestyle`: Tea master: Keeps a tea ritual; spirit teas calm the mind. (tam_ma_resist_pct +3)

### 2. Stats & Foundation
- **Archetype:** `dan_su` · **Root Elements:** moc:82, thuy:44 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:70, can_cot:52, than_hon:68, khi_van:60, dao_tam:54, mi_luc:88
- **Skills:** dan_dao:6, linh_thuc:5

### 3. Techniques & Unlocked Combat Arts
- **MAIN `canon-of-longing`** — Canon of Longing (Tương Tư Kinh) (Tier 2, Layer 11/12) | Passives/Bonuses: tam_ma_resist_pct +10; linh_luc_pct +14; stack_effect_pct +16 [moc, debuff]; stack_duration_pct +20 [moc, debuff]; status_duration_pct +16 [curse]; attack_pct +12 [over_time, moc]; linh_luc_regen_inc_pct +5 | Unlocks: `a-branch-in-spring, gather-more, the-second-cup`
- **AUX_1 `rotting-canopy-canon`** — Rotting Canopy Canon (Hủ Quan Điển) (Tier 2, Layer 9/12) | Passives/Bonuses: tam_ma_resist_pct +10; lifespan_years +10; stack_effect_pct +10 [moc]; stack_duration_pct +16 [moc]; status_duration_pct +12 [curse]; art_speed_pct +6 [moc]; leech_health_pct +8; attack_pct +6 [chaos]; art_cost_health_pct +8 | Unlocks: `thorn-rain, blight-canker, bloodroot-pact, thornling-grove`
- **AUX_2 `thorn-and-ink-verses`** — Thorn and Ink Verses (Cức Mặc Thi) (Tier 1, Layer 8/9) | Passives/Bonuses: khi_huyet_pct +10; healing_pct +8; leech_health_pct +15; attack_pct +6 [seal]; basic_speed_pct +12; khi_huyet_pct +2 | Unlocks: `marching-dirge, thorn-lullaby, blood-ink-writ`
- **Unlocked Combat Arts (10 total):**
  - `a-branch-in-spring` (A Branch in Spring (Xuân Phát Chi), from `tech:canon-of-longing`) — `elem/wood` tags=[wood,poison] cd=5s cost=0.04 c_art=1.2 | Mechs: debuff=1stk/10s; counters=[branch_on,branch_feed,branch_self]; triggers=[hit_landed,pulse,pulse,pulse,status_applied]
    - *Rule:* Plants a red bean in the foe: a light Wood hit laying 1 Wood poison stack (10 s) that grows by 1 Wood stack each second while un-cleansed; it stops growing (keeping existing stacks) once the holder goes 4 s without laying another Wood poison.
  - `gather-more` (Gather More (Đa Thải Hiệt), from `tech:canon-of-longing`) — `elem/wood` tags=[wood,poison,heavy] cd=8s cost=0.05 c_art=1.8 | Mechs: counters=[poison_age]; guards(1); triggers=[pulse,pulse,hit_landed,hit_landed]
    - *Rule:* When the foe holds 4 or more Wood poison stacks, harvests every Wood poison on the foe at once: deals Chaos damage scaled by both the seconds the poison has ripened (0.12 per second) and the stacks consumed (0.18 per stack), and heals you for 0.4 % max health per second of age and per stack harvested.
  - `the-second-cup` (The Second Cup (Đệ Nhị Bôi), from `tech:canon-of-longing`) — `elem/wood` tags=[wood,charm,curse] cd=12s cost=0.04 c_art=0 | Mechs: counters=[cup_weaken]; guards(1); triggers=[art_fired,always,was_hit,evaded]
    - *Rule:* A charm: the foe is Charmed for 2 s (holding its arts, including escape and cleanse arts, and holding your damaging arts while active), and its first art after the charm ends deals 20 % less damage.
  - `thorn-rain` (Thorn Rain (Thích Vũ), from `tech:rotting-canopy-canon`) — `elem/wood` tags=[wood,poison,thorn,quick] cd=5s cost=0.04 c_art=2.4 | Mechs: split=[0.2, 0.2, 0.2, 0.2, 0.2, 0.2]; triggers=[hit_landed,crit]
    - *Rule:* Splits into 6 thorns; each thorn that lands lays 1 Poison stack for 6 s and each crit thorn lays 1 more. Every thorn rolls to crit and to be evaded on its own.
  - `blight-canker` (Blight Canker (Hủ Căn), from `tech:rotting-canopy-canon`) — `elem/wood` tags=[wood,poison,curse,canker] cd=6s cost=0.04 c_art=1.3 | Mechs: debuff=2stk/8s; empower(3); statuses=[stagnation(3s)]; triggers=[tick_dealt,tick_dealt]
    - *Rule:* Hits, lays 2 Poison stacks for 8 s and 3 Stagnation. While the foe is stagnated, your Chaos ticks add more Stagnation (twice a pulse); at 10 Stagnation they also curse it with Withering. Fired into 6 Stagnation, or eating 15 Poison stacks, or after 3 canopy arts in a pulse, it hits four times as hard and drives the curse deeper.
  - `bloodroot-pact` (Bloodroot Pact (Huyết Căn Khế), from `tech:rotting-canopy-canon`) — `elem/wood` tags=[wood,poison,root,heavy] cd=6s cost=0.02 c_art=1.5 | Mechs: debuff=3stk/10s; hp_cost=0.06; triggers=[tick_dealt,art_fired]
    - *Rule:* Costs 6 % of your health besides a little linh lực; hits and lays 3 Poison stacks for 10 s. Once a pulse a Chaos tick you deal heals you for 0.2 % of your health for every 10 Poison stacks on the foe, and fired into 15 Poison stacks the pact repays the blood in full.
  - `thornling-grove` (Thornling Grove (Thích Linh Lâm), from `tech:rotting-canopy-canon`) — `elem/wood` tags=[wood,poison,summon,grove] cd=8s cost=0.05 c_art=1.4 | Mechs: debuff=2stk/10s; steps(2); triggers=[art_fired,hit_landed]
    - *Rule:* Hits, lays 2 Poison stacks for 10 s and raises a Thornling that strikes with Chaos every 2 s for 12 s; each Thornling strike seeds 1 Poison stack. Fired again with 10 Poison on the foe, 2 canopy arts in a pulse, or 14 s since the last grove, a second Thornling rises and the hit triples; the firing after that, with 25 Poison, 3 Stagnation or 3 canopy arts in a pulse, raises two more, eats up to 15 Poison to raise one more per 5, and hits six times as hard.
  - `marching-dirge` (Marching Dirge (Hành Quân Khúc), from `tech:thorn-and-ink-verses`) — `elem/-` tags=[song,stance,form] cd=3s cost=0.03 c_art=0 | Mechs: states=[march]; counters=[measure]; triggers=[pulse,art_fired,art_fired,art_fired]
    - *Rule:* Playing it starts the march: your arts and basic attack run 20 % faster but cost 20 % more, and each pulse adds a Measure. Playing it again ends the march in a finale of one free hit for every Measure, with no limit.
  - `thorn-lullaby` (Thorn Lullaby (Cức Mộng Ru), from `tech:thorn-and-ink-verses`) — `elem/-` tags=[song,heal,soul] cd=6s cost=0.05 c_art=1.8 c_heal=0.6 | Mechs: triggers=[art_fired,heal_restored]
    - *Rule:* Heals you and raises a body shield of 8 % of your health. Every time you are healed, from any source, thorns of the song strike the foe's soul (up to 3 times a pulse).
  - `blood-ink-writ` (Blood-Ink Writ (Huyết Mặc Phù), from `tech:thorn-and-ink-verses`) — `elem/-` tags=[seal,talisman,blood] cd=3s cost=0.03 c_art=0.85 | Mechs: statuses=[withering(4s),stagnation(1s)]; hp_cost=0.03; triggers=[always]
    - *Rule:* Written in your own blood: it costs 8 % of your health on top of its linh lực, and brands the foe with Withering and Stagnation. Every different status on the foe makes your seal arts 4 % stronger, with no limit.

### 4. Gear & Artifact Sets
- **Named `hd-phi-hong`** — Phi Hồng, Flying Red (Phi Hồng Kiếm) (G4, base `phi_kiem`, el `moc`, fam `wood`) [unique, holder=nghe_hong_dau(MATCH)] | Mods: attack_pct +22 [sword]; crit_chance_pct +8 [sword]; stack_effect_pct +20 [moc, debuff]; khi_huyet_pct +8
  - *Item Effect* **Half of a Pair**: Phi Hồng, Flying Red: while Tàn Hồng is not held by the same person, this sword's crit chance (+8 % [sword]) counts only against a foe carrying your Wood stacks. Held together with Tàn Hồng, each crit with either sword scatters a petal that gives the foe one Wood stack (Tàn Hồng is lost in slot V-1).
- **Named `hd-red-bean-robe`** — Robe of Red Beans (Hồng Đậu Bào) (G4, base `dao_bao`, el `moc`, fam `wood`) [unique, holder=nghe_hong_dau(MATCH)] | Mods: khi_huyet_pct +12; stack_duration_pct +30 [moc, debuff]; evade_pct +6; status_resist_pct +12
- **Named `hd-second-cup-pot`** — Pot of the Second Cup (Đệ Nhị Bôi Hồ) (G4, base `ho_lo`, el `moc`, fam `wood`) [unique, holder=nghe_hong_dau(MATCH)] | Mods: stack_effect_pct +24 [moc, debuff]; attack_pct +18 [over_time]; status_duration_pct +14; linh_luc_pct +10
- **Artifact Sets (Active & Partial):**
  - **Tea at the Manor (Trang Trà Song Bảo)** (`hd-tea-at-the-manor`, 2/2 — COMPLETE) | Equipped: `hd-red-bean-robe, hd-second-cup-pot`
    - *Unlocked (2pc):* stack_effect_pct +12 [moc, debuff]; status_duration_pct +6 | Effect **The Second Cup (Đệ Nhị Bôi)**: Tea at the Manor, full set (2 pieces): once per foe each fight, when the foe carries eight or more of your Wood Poison stacks, they drink the second cup: they are Charmed (2 s), their Wood Poison batches refresh, and they gain 2 Heavy Breath (4 s).
    - *Set Story:* The robe and the pot are the mistress's own, made for the gracious door. She wears them beside Phi Hồng, which is half of another pair, Lạc Anh's twin swords. That pair waits on Tàn Hồng and is not part of this set.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `moc` · **Targets (6):** 2 keystones, 4 notables
  - **KEYSTONE `9015` Strangling Vines (Đằng Triền)**: stack_effect_pct +120 [moc, debuff]; attack_pct +30 [moc] | Effect **Strangling Vines (Đằng Triền)**: Each time the foe reaches 5 Wood debuff stacks, it is Slowed Time for 1 s (once per 6 s). Closes: art speed -15 %. | **CLOSES (Downside):** art speed −15 % (`art_speed_pct` −15)
  - **KEYSTONE `6618` Ten Thousand Poisons (Vạn Độc)**: stack_effect_pct +100 [moc, debuff]; attack_pct +50 [poison] | Effect **Ten Thousand Poisons (Vạn Độc)**: Your Poison batches last until the fight ends. Closes: your hits deal 25 % less. | **CLOSES (Downside):** hit damage -25 %
  - `notable 6375` **Venom Surge (Độc Dũng)**: attack_pct +8 [poison]; stack_effect_pct +16 [moc, debuff]
  - `notable 6199` **Serpent Fang (Xà Nha)**: stack_effect_pct +16 [moc, debuff]; attack_pct +8 [poison]
  - `notable 6388` **Bitter Leaf (Khổ Diệp)**: attack_pct +8 [poison]; stack_effect_pct +16 [moc, debuff]
  - `notable 6386` **Venom Leaf (Độc Diệp)**: attack_pct +8 [poison]; attack_pct +6 [moc]
- **The Way:** canonical=`mi` · facet=`Mị Lực (Allure) / Mê Hoặc (Enthral)` · unlocked=`mi` · scripted=`none`
  - **Way `mi` (Mị Đạo — Khuynh Thành):** Charm — City-Toppling Beauty. Enthralling soul control, hybrid Fire-and-Soul Fox Fire, opening-glance hesitation, allure dampening, and silver-tongued persuasion. (theme_stats: `attack_pct, co_duyen_pct, dao_tam, evade_pct, mission_income_pct, soul_res_pct, stack_effect_pct, status_duration_pct, x_soul`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `48128.8` (Global Rank `#50`, Realm Pct `96.5%`, vs Realm Median `1.360x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`10` · mechanic_arts=`10` · roles=`companion_summon, counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`counters, debuff, effects, empower, guards, heal, hp_cost, shield, split, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`wood` (5 layers) · enabler_layers=`5` · coherence=`93.1%` (`27` matched / `2` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Wood · 5-layer synergy · 10 mechanic arts (9 roles) · 93% coherent · 96% realm Elo
- **Dead Scoped Mods:** `item:hd-phi-hong:attack_pct['sword']; item:hd-phi-hong:crit_chance_pct['sword']`
- **Next Build Level Gaps (blocking BL9):** `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=6/7, keystones=2, aux=2]

---

## #22 — Hình Trọng Sơn (邢重山) [`hinh_trong_son`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 2) · Age 340y · Sex `M` · Tier `A` · CL `7` / BL `8`
- **Name Gloss:** Heavy mountain
- **Sect / Rank / Role:** Lạc Hà Tông (trung/great; Sect of the Drifting Sunset Clouds) | Rank: truong_lao | Role: Warden of the Miasma Watch at the ruin of Vô Định Thành; the sect's war party
- **Wants:** To break the Compact that Thiên Xu wrote over Lạc Hà's dead and take the river tolls back from Tùng Đào, with the Watch ready to call the plain to war the night the pact is signed.
- **Secret:** Since 1190 he has met Thính Vũ's war elder Cố Dạ Lan three times at the edge of the miasma. They are drafting a second pact like the founders' oath of 788 (C155). He has told no one: not his master, not his daughter, not the head. Since last spring he has bought war bells for the Watch from Minh Loan Các, alarms tuned to frighten men, which the head has not ordered. He pays Yến Bội Ngọc (yen_boi_ngoc) in the bronze the miasma gives back, which the Watch used to bury. And since last spring he has signed a night truce with the Tùng Đào captain at the Watch to keep the river quiet until the pact is ready: the lantern burns green on the nights the captain's ferries pass, so Lô Xướng Vãn (lo_xuong_van) sends his patrol boats out into an empty river and begins to think they are cursed.
- **Authored Build Thesis (`build_note`):** Drops the anchor, lays One Colour, and outlasts anything that walks out of the grey.
- **Traits:** `personality`: Wrathful: status_resist_pct +6; qi_deviation_pct +2.4; Vengeful: escape_pct +2.4; tam_ma_resist_pct -1.6; Faithless: escape_pct +2.4; mission_income_pct -3.4 | `calling`: Strategist: escape_pct +1.2; cultivation_speed_pct -0.5 | `gained`: Embittered: status_resist_pct +3; tam_ma_resist_pct -0.8; trigger: betrayed | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Robust (T2): Bone and body (căn cốt) gift. (can_cot +12; khi_huyet_pct +4) | `path`: Poison-proofed: Ate poisons for years to build a tolerance; poison is their tool too. (dan_doc_resist_pct +12; status_resist_pct +4) | `coping`: Vow of vengeance: Copes by living for one revenge. (attack_pct +3)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** tho:78, kim:46 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:60, can_cot:82, than_hon:58, khi_van:46, dao_tam:72, mi_luc:54
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `sunset-cloud-canon`** — Drifting Sunset Cloud True Canon (Lạc Hà Chân Kinh) (Tier 3, Layer 9/15) | Passives/Bonuses: khi_huyet_pct +12; defense_pct +12; tam_ma_resist_pct +10; khi_huyet_pct +6.6; health_regen_inc_pct +13.3; dao_tam +1.33; breakthrough_chance +0.8; stack_effect_pct +14 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; attack_pct +8 [tho]; linh_luc_regen_inc_pct +14 | Unlocks: `the-sunset-clouds-fly-with-the-lone-duck, sinking-weight, second-spring, last-light-on-the-field`
  - *Tech Effect* **The Glow Deepens (Hà Thâm)**: Drifting Sunset Cloud True Canon (passive art, layer 3, authored wish d3): your glow clock is the fight's time plus 1.5 s per damaging blow taken this fight (approximating 1 s per 2 % max health lost to blows; healing never lowers it). For every 6 s on your glow clock, your Earth arts deal 4 % more damage, with no cap.
- **AUX_1 `long-sky-one-colour`** — Autumn Water and the Long Sky (Thu Thủy Trường Thiên Kinh) (Tier 2, Layer 8/12) | Passives/Bonuses: khi_huyet_pct +10; defense_pct +10 | Unlocks: `quarry-offering, one-colour, geese-startled-by-the-cold`
  - *Tech Effect* **Geese Line**: Standard of the First File (d17): while the standard stands (+8) and while Geese Stance holds (+8), you gain +8 block rating for each anchor of the file.
- **Unlocked Combat Arts (7 total):**
  - `the-sunset-clouds-fly-with-the-lone-duck` (The Sunset Clouds Fly with the Lone Duck (Lạc Hà Cô Vụ Tề Phi), from `tech:sunset-cloud-canon`) — `elem/earth` tags=[earth,formation] cd=4s cost=0.05 c_art=0 | Mechs: states=[sunset-cloud]; counters=[sunset_cloud,glow_clock]; guards(1); triggers=[art_fired,art_fired,pulse,pulse,pulse,pulse,pulse,was_hit]
    - *Rule:* Raises a glowing cloud (a Field) for 10 s (enters the Sunset Cloud Field stance if you hold no other stance, so it never overwrites Mountain Stance). Each second while the cloud stands, the foe gains 1 Earth stack (10 s) and you heal 1 % of your health; at 5 or more Earth stacks on the foe, it also takes 1 Slowed Time (2 s). Also keeps your glow clock: +1 s each second of the fight plus +1.5 s per damaging blow taken (never wound back by healing).
  - `sinking-weight` (Sinking Weight (Trầm Trọng Ấn), from `tech:sunset-cloud-canon`) — `elem/earth` tags=[earth,seal,weight] cd=6s cost=0.06 c_art=2.6 | Mechs: debuff=3stk/6s; steps(2); triggers=[step_unlocked]
    - *Rule:* An Earth seal that lays 3 Earth stacks on the foe. Fired again it spends 6 of them for a heavier hit and 2 Slowed Time (or opens on 4 Strata), then spends 9 for a 3.5 times hit, 3 more Slowed Time and a 2 s delay on every foe art (or opens in Mountain Stance, or on a foe already Slowed 4 deep).
  - `second-spring` (Second Spring (Tái Xuân), from `tech:sunset-cloud-canon`) — `elem/wood` tags=[wood,heal,spring] cd=8s cost=0.05 c_art=0 c_heal=2.5 | Mechs: steps(2); counters=[spring,seed]; guards(1); triggers=[heal_restored,heal_restored]
    - *Rule:* Heals you when you are at 95 % health or less. Every heal from a healing art counts a Spring, and at 3 Springs your last art fires again at 40 % (once more per further 3), resetting the count. Fired with 6 Wood stacks, 2 Seeds or in Rooted Form it heals more and strikes; the firing after that, with 3 Springs or you at 40 % health or less, heals hugely, strikes for a great hit and fires your last art again in full.
  - `last-light-on-the-field` (Last Light on the Field (Tàn Chiếu Điền), from `tech:sunset-cloud-canon`) — `phys/earth` tags=[earth,heavy] cd=7s cost=0.06 c_art=1.8 | Mechs: counters=[glow_clock]; guards(1); triggers=[art_fired]
    - *Rule:* Calls the cloud down on the foe. Cannot fire until 10 s on your glow clock (or fight time), unless the foe carries 10 or more Earth stacks. Consumes all Earth debuff stacks on the foe and deals 12 % more Earth damage per stack consumed, with no cap.
  - `quarry-offering` (Quarry Offering (Thạch Tế), from `tech:long-sky-one-colour`) — `elem/earth` tags=[earth,heavy,offering] cd=5s cost=0.08 c_art=0.8 | Mechs: buff=2stk/10s; steps(2); hp_cost=0.07; triggers=[art_fired,always,step_unlocked,step_unlocked]
    - *Rule:* Costs 7 % of your health as well as linh lực, gives 8 Earth stacks for 15 s, and every 5 Earth stacks you hold make your Earth hits deal 3 % more (no cap). Fired again with 8 stacks it spends 8 for a 1.8 times hit and heals 5 %; then with 14 stacks and either 3 deep-vein arts in 8 s or under 40 % health it spends 14 for a 4.5 times Sundering hit and heals 10 %.
  - `one-colour` (One Colour (Nhất Sắc), from `tech:long-sky-one-colour`) — `elem/earth` tags=[earth,formation] cd=6s cost=0.05 c_art=0 | Mechs: states=[one-colour]; counters=[one_colour]; guards(1); triggers=[art_fired,art_fired,pulse,pulse,pulse,always,art_fired]
    - *Rule:* A field 12 s long (enters One Colour Field if you hold no other stance): you gain +15 % evasion (foes lose 15 % accuracy) while the field holds, and your Earth arts strike again for 30 % of their damage.
  - `geese-startled-by-the-cold` (Geese Startled by the Cold (Nhạn Trận Kinh Hàn), from `tech:long-sky-one-colour`) — `elem/earth` tags=[earth,formation,ward] cd=5s cost=0.03 c_art=0 | Mechs: counters=[geese_cold]; guards(1); triggers=[art_fired,always,was_hit]
    - *Rule:* Raises a ward (4 % of maximum health) and braces the formation for the fight: while your field is up, you take 8 % less damage, your Earth debuffs last 25 % longer (+2 s on 8 s stacks), and once per pulse 15 % of a damaging blow is mended immediately (standing 1v1 approximation of the held-damage line).

### 4. Gear & Artifact Sets
- **Named `lh-miasma-watch-lantern`** — Lantern of the Miasma Watch (Thủ Chướng Đăng) (G3, base `dang`, el `tho`, fam `earth`) [unique, holder=hinh_trong_son(MATCH)] | Mods: dan_doc_resist_pct +14; status_resist_pct +12; khi_huyet_pct +10; health_regen_inc_pct +20
  - *Item Effect* **The Flame Turns Green**: Lantern of the Miasma Watch: the lantern burns green whenever you carry a poison (Wood debuff) or miasma (Corpse Rot) stack. Each second while it burns green, 1 poison stack is shed from you (poison fades roughly twice as fast) and Corpse Rot is shed once every 3 s.
- **Named `lh-ruin-warden-anchor`** — Anchor of the Ruin Warden (Phế Thành Mao) (G3, base `mao`, el `tho`, fam `earth`) [unique, holder=hinh_trong_son(MATCH)] | Mods: attack_pct +14 [tho]; stack_effect_pct +22 [tho, debuff]; stack_duration_pct +26 [tho, debuff]; khi_huyet_pct +6
- **Named `lh-grey-felt-watch-coat`** — Watch-Coat of Grey Felt (Hôi Chiên Thủ Bào) (G3, base `giap`, el `tho`, fam `earth`) [unique, holder=hinh_trong_son(MATCH)] | Mods: khi_huyet_pct +12; dan_doc_resist_pct +12; defense_pct +8; health_regen_inc_pct +16
- **Artifact Sets (Active & Partial):**
  - **The Miasma Watch (Thủ Chướng Tam Bảo)** (`lh-miasma-watch`, 3/3 — COMPLETE) | Equipped: `lh-miasma-watch-lantern, lh-ruin-warden-anchor, lh-grey-felt-watch-coat`
    - *Unlocked (2pc):* dan_doc_resist_pct +8; khi_huyet_pct +6
    - *Unlocked (3pc):* none | Effect **Outlast the Grey (Trì Cửu Hôi Trung)**: The Miasma Watch, full set (3 pieces): each poison or miasma stack the Lantern sheds heals you 1 % of your health over 3 s (0.33 % per pulse) and loads 1 Earth stack onto your next anchor hit (Anchor Drop). When you lay an Earth stack that brings the foe to 6 or more Earth stacks, its clock stops for 1.5 s and it is Bound for 2 s (once every 12 s).
    - *Set Story:* The warden's lantern, anchor and coat, all made in 806 and handed from warden to warden. Hình Trọng Sơn holds all three; whoever keeps the Watch after him inherits the set.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `tho` · **Targets (7):** 1 keystones, 6 notables
  - **KEYSTONE `9009` Mountain's Weight (Sơn Nhạc Trọng)**: khi_huyet_pct +50; attack_pct +30 [tho] | Effect **Mountain's Weight (Sơn Nhạc Trọng)**: Your hits deal L5 +4 for each 10 % of maximum health you hold above the foe's, cap +32. Closes: art speed -20 %. | **CLOSES (Downside):** art speed −20 % (`art_speed_pct` −20)
  - `notable 707` **Solid Ground (Kiên Địa)**: dao_tam +1.33; khi_huyet_pct +6.6
  - `notable 3432` **Gate of Faith (Tín Môn)**: breakthrough_chance +0.8; dao_tam +1.33
  - `notable 3449` **Blessed Basin (Phúc Địa)**: khi_huyet_pct +6.6; health_regen_inc_pct +13.3
  - `notable 3324` **Crushed Stone (Toái Thạch)**: attack_pct +6 [tho]; crit_damage_pct +20 [tho]
  - `notable 3327` **Millstone (Thạch Ma)**: attack_pct +10 [tho, slow]; crit_damage_pct +15 [tho] | Effect **Grinding Weight (Trọng Ma)**: Your slow arts apply a stack of Slowed Time, once per art firing.
  - `notable 3569` **Warding Stone (Trấn Thạch)**: status_resist_pct +10; khi_huyet_pct +6.6
- **The Way:** canonical=`han` · facet=`Ghi Hận (Grudges) / Hận Ý` · unlocked=`han` · scripted=`none`
  - **Way `han` (Hận Đạo — Hận Hải Nan Điền):** Hatred — a Sea of Hatred No One Can Fill. Sworn Nemesis hunts, World Database grudge lists, retaliatory Vengeance scaling, deadly Blood Oaths, and heart-demon fueled qi. (theme_stats: `attack_pct, crit_damage_pct, dao_tam, khi_huyet_pct, linh_luc_regen_pct, pierce_pct, status_resist_pct, tam_ma_resist_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `42513.4` (Global Rank `#74`, Realm Pct `84.9%`, vs Realm Median `1.202x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`7` · mechanic_arts=`7` · roles=`counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, cleanse, counters, debuff, effects, guards, heal, hp_cost, states, statuses, steps`
- **Synergy & Coherence:** focal=`earth` (5 layers) · enabler_layers=`5` · coherence=`90.9%` (`10` matched / `1` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Earth · 5-layer synergy · 7 mechanic arts (8 roles) · 91% coherent · 85% realm Elo
- **Dead Scoped Mods:** `tree:3327:attack_pct['tho', 'slow']`
- **Next Build Level Gaps (blocking BL9):** `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=7/7, keystones=1, aux=1]

---

## #23 — Đỗ Tinh Hà (杜星河) [`do_tinh_ha`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `nguyen_anh` (Nguyên Anh stage 2) · Age 640y · Sex `M` · Tier `A` · CL `7` / BL `8`
- **Name Gloss:** The river of stars
- **Sect / Rank / Role:** Thiên Xu Tông (trung/great; Sect of the Heavenly Pivot) | Rank: truong_lao | Role: First elder of Thiên Xu Tông (age 640); its second head, 760-1150, who stepped down for his disciple
- **Wants:** To find the Thiết Mã banner and tally before he dies, and to bury them with Quý under the barrow.
- **Secret:** He gave the order that sent Quý's army down onto Chiết Kích Nguyên knowing Lạc Hà's miasma array was laid there, because a war ended in one day was cheaper than ten more years of it. Lôi Vô Danh heard him give it, and took the banner so that no one could ever send that army anywhere again.
- **Authored Build Thesis (`build_note`):** Four centuries of the Pivot's wars: stands, weighs, waits, and kills with one called thrust of the rebel's spear.
- **Traits:** `personality`: Patient: cultivation_speed_pct +1; travel_speed_pct -8; Vengeful: escape_pct +2.4; tam_ma_resist_pct -1.6; Faithless: escape_pct +2.4; mission_income_pct -3.4 | `calling`: Strategist: escape_pct +1.2; cultivation_speed_pct -0.5 | `gained`: Battle-hardened: status_resist_pct +3; healing_taken_pct -2.4; trigger: war_victory; Grudge: evade_pct +0.8; tam_ma_resist_pct -0.8; trigger: wronged_by_target | `upbringing`: Servant-born: Born to the sect's servants; rose from sweeping halls. (cultivation_speed_pct +2; escape_pct +2) | `talent`: Dao-hearted (T3): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +20; tam_ma_resist_pct +12); Robust (T2): Bone and body (căn cốt) gift. (can_cot +12; khi_huyet_pct +4) | `path`: Tribulation survivor: Faced heaven's lightning and lived (crossing a great gate or surviving a failed wave). (khi_huyet_pct +4; status_resist_pct +4) | `health`: Old wound: A wound that never closed properly; aches before rain. (khi_huyet_pct -4) | `coping`: Vow of vengeance: Copes by living for one revenge. (attack_pct +3)

### 2. Stats & Foundation
- **Archetype:** `kiem_tu` · **Root Elements:** kim:90, tho:62 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:76, can_cot:78, than_hon:70, khi_van:55, dao_tam:82, mi_luc:60
- **Skills:** tran_phap:6

### 3. Techniques & Unlocked Combat Arts
- **MAIN `heavenly-pivot-true-canon`** — Heavenly Pivot True Canon (Thiên Xu Chân Kinh) (Tier 3, Layer 14/15) | Passives/Bonuses: defense_pct +12; than_thuc_pct +12; tam_ma_resist_pct +10; stack_effect_pct +16 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; attack_pct +8 [kim]; damage_more +3 [kim]; linh_luc_regen_inc_pct +16 | Unlocks: `the-pivot-does-not-turn, mountain-stance, weigh-the-heart, north-star-writ, stone-warden-call`
  - *Tech Effect* **The Pole Draws from the Vein (Xu Cực Dẫn Mạch)**: Heavenly Pivot True Canon, a passive art from layer 4 (authored wish d8): while you are Composed, you regain 0.2 % of your maximum linh lực each second for every 3 Earth stacks (Weights) on the foe, rounded down, with no cap.
- **AUX_1 `drawn-out-edge-canon`** — Drawn-Out Edge Canon (Trì Nhận Kinh) (Tier 2, Layer 12/12) | Passives/Bonuses: attack_pct +8; khi_huyet_pct +8; art_speed_pct +15 [slow]; crit_chance_pct +9 [sword]; crit_damage_pct +30 [sword]; stack_duration_pct +15 [sword] | Unlocks: `phantom-sword, coiling-thrust, flying-sword`
- **AUX_2 `army-breaker-spear`** — Army-Breaker Spear (Phá Quân Thương Quyết) (Tier 2, Layer 11/12) | Passives/Bonuses: attack_pct +8; khi_huyet_pct +10; crit_damage_pct +30 [physical]; pierce_pct +6; block_rating +10; linh_luc_regen_inc_pct +8 | Unlocks: `the-seventh-star-falls, coiling-thrust, sundering-wedge`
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
  - `phantom-sword` (Phantom Sword (Huyễn Ảnh Kiếm), from `tech:drawn-out-edge-canon`) — `phys/-` tags=[sword,echo,afterimage] cd=3s cost=0.04 c_art=1.2 | Mechs: steps(2); counters=[afterimage]; triggers=[hit_landed,crit,crit]
    - *Rule:* Each of its hits and each crit of yours leaves an Afterimage; on a crit with 3 Afterimages, your last art fires again at 60 % and spends them. Fired with 4 Afterimages, Flurry Stance on, or 3 Bleed on the foe it hits 1.3 times as hard; the firing after that needs 7 Afterimages and either three canon arts in one pulse, you at 40 % health or less, or Flurry on; it spends 6 Afterimages and is three cuts of 2.8 times the force.
  - `coiling-thrust` (Coiling Thrust (Triền Thương Đột), from `tech:drawn-out-edge-canon`) — `phys/-` tags=[spear,reach,coil] cd=3s cost=0.04 c_art=1.3 | Mechs: steps(2); counters=[coil]; triggers=[art_fired]
    - *Rule:* Every spear or bow art of this canon you fire adds a Coil, with no cap. With 4 Coils, 3 Slowed Time on the foe, or two canon arts fired in one pulse the thrust spends 4 Coils and hits 2.2 times as hard; the thrust after that needs 6 Coils and either 4 Slowed Time or a Nocked Arrow loosed within 3 s; it spends 6 Coils and becomes five thrusts of 3.5 times the force that lay Exposed.
  - `flying-sword` (Flying Sword (Phi Kiếm), from `tech:drawn-out-edge-canon`) — `phys/-` tags=[sword,summon,heavy] cd=8s cost=0.06 c_art=1.5 | Mechs: empower(1); counters=[afterimage]; triggers=[art_fired,hit_landed]
    - *Rule:* Strikes once, then sends out a flying sword that hits every 1.5 s for 12 s; each firing adds another sword with no cap, and sword hits leave Afterimages. With 3 Afterimages and either three canon arts in one pulse, 4 Bleed on the foe, or 10 s since the last firing, the strike hits 2.8 times as hard and sends out 2 extra swords.
  - `the-seventh-star-falls` (The Seventh Star Falls (Dao Quang Lạc), from `tech:army-breaker-spear`) — `phys/metal` tags=[spear,metal,heavy,called] cd=6s cost=0.05 c_art=1.6 | Mechs: counters=[momentum]; triggers=[pulse,hit_landed,pulse,always,art_fired,art_fired,hit_landed]
    - *Rule:* The Army-Breaker's waited thrust, and the spear's Momentum (with the authored wish d21, The Army Fights, the Marshal Waits). Each full second in which you fire no damaging or movement art and evade nothing (the Composed clock: an evade is an act) adds 1 Momentum, and each second one of your companions' or summons' hits lands while you wait adds 1 more (their hits are not yours, so they keep your wait). Momentum loses a twentieth of itself each second; each second of waiting past the fifth costs 1 % of your linh lực. This thrust deals 5 % more for each Momentum, ignores the foe's block and passes half of its ward shields (bypass 0.5, the engine's cap), then spends all the Momentum. With full Momentum (10 or more) it also breaks the foe's guard open: Exposed for 3 s (the engine's reading of "breaks one formation link or summoned ward"). The basic attack does not break the wait (the Composed clock's rule).
  - `sundering-wedge` (Sundering Wedge (Liệt Thạch Tiết), from `tech:army-breaker-spear`) — `phys/metal` tags=[metal,seal,curse,wedge] cd=5s cost=0.04 c_art=0.45 | Mechs: steps(2); statuses=[sundered(9s)]
    - *Rule:* A Physical hit that lays 2 Sundered (-150 resistance points a stack, up to 3) for 6 s. Fired into a foe already at 2 Sundered, or with another art of this canon fired that pulse, it cracks them open: 2.5 times the force and Exposed for 3 pulses. The firing after that, with the foe at 2 Sundered and either 6 Metal stacks on it or another canon art fired that pulse, breaks up to 12 stacks (each 3 broken a free 0.6 hit) for 4 times the force and Exposed again.

### 4. Gear & Artifact Sets
- **Named `tx-pha-quan-spear`** — Army-Breaker Spear (Phá Quân Thương) (G4, base `phi_kiem`, el `kim`, fam `metal`) [unique, holder=do_tinh_ha(MATCH)] | Mods: attack_pct +22 [physical]; crit_damage_pct +40 [physical]; pierce_pct +10; art_speed_pct +10 [kim]; stack_effect_pct +20 [kim, debuff]
  - *Item Effect* **The Called Blow**: Army-Breaker Spear (authored wish d21): after 3 s in which you strike nothing (no damaging or movement art and no evade, the Composed clock; your companions', summons' and the basic attack's hits do not count), your next spear art is a certain crit and ignores block. If its hit leaves a ward of the foe broken (its main ward down for want of linh lực, or a stance ward it raised gone), the wait for the next called blow (that one only) is halved to 1.5 s.
- **Named `tx-breaker-scale-coat`** — Scale Coat of the Broken Army (Phá Quân Lân Giáp) (G4, base `giap`, el `kim`, fam `metal`) [unique, holder=do_tinh_ha(MATCH)] | Mods: khi_huyet_pct +16; defense_pct +10; block_rating +15; resist_pct +150 [physical]
- **Named `tx-waiting-stone`** — Waiting Stone (Đãi Thạch Bội) (G4, base `ngoc_boi`, el `tho`, fam `earth`) [unique, holder=do_tinh_ha(MATCH)] | Mods: than_thuc_pct +6; stack_effect_pct +26 [tho, debuff]; stack_duration_pct +30 [tho, debuff]; crit_damage_pct +30 [physical]
- **Artifact Sets (Active & Partial):**
  - **Army-Breaker's Harness (Phá Quân Tam Kiện)** (`tx-breaker-harness`, 3/3 — COMPLETE) | Equipped: `tx-pha-quan-spear, tx-breaker-scale-coat, tx-waiting-stone`
    - *Unlocked (2pc):* crit_damage_pct +20 [physical]; khi_huyet_pct +8
    - *Unlocked (3pc):* none | Effect **The Called Thrust (Điểm Thương)**: Army-Breaker's Harness, full set: each full second in which you strike nothing (no damaging or movement art and no evade: the Composed clock, Combat rule 25) lays 1 Earth stack for 12 s on the foe. The Army-Breaker's waited thrust (The Seventh Star Falls) spends them all as it fires, before it strikes; if it spends 5 or more, it first breaks the foe's guard entirely: Exposed for 4 s, laid before its hit lands (the engine's reading of "breaks the foe's ward entirely"). Spent before the strike, they no longer weigh on the thrust's own hit (the Pivot's Metal bonus per Earth stack reads 0 for it). The engine cannot tell which Earth stacks the waiting laid, so the thrust counts and spends every Earth stack on the foe, the Pivot's Weights too.
    - *Set Story:* Spear, coat and stone are what Đỗ Tinh Hà brought back from Phá Quân Môn in 874: the rebel's weapon, the rebel's armour, and the pebble he held while he waited at the gate. They have never been apart; the set dies with him or passes whole.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `kim` · **Targets (8):** 2 keystones, 6 notables
  - **KEYSTONE `9000` Keen Edge (Lợi Phong)**: pierce_pct +25; crit_damage_pct +83.3 | Effect **Keen Edge (Lợi Phong)**: Your hits ignore the foe's block. Closes: your own block rating counts nothing. | **CLOSES (Downside):** your own block rating counts nothing
  - **KEYSTONE `4678` Called Blow (Báo Chiêu)**: crit_damage_pct +83.3; art_speed_pct +41.6 | Effect **Called Blow (Báo Chiêu)**: Your crit chance is counted on a visible meter, not rolled (Effects Formulas A). Closes: crit chance cap 0.50 -> 0.35. | **CLOSES (Downside):** crit chance cap 0.50 -> 0.35
  - `notable 723` **Metal Marrow (Kim Tủy)**: can_cot +1.33; attack_pct +6 [kim]
  - `notable 4141` **Serpent Spear (Xà Mâu)**: attack_pct +6 [kim]; accuracy_pct +8
  - `notable 3461` **Mountain Hollow (Sơn Cốc)**: khi_huyet_pct +6.6; resist_pct +125 [physical]
  - `notable 4407` **Plum Blossom Spear (Mai Hoa Thương)**: crit_damage_pct +13.3; linh_luc_on_crit_pct +0.63
  - `notable 4625` **Sky Halberd (Phương Thiên Kích)**: block_rating +10; attack_pct +5 [physical]
  - `notable 4660` **Forest of Halberds (Kích Lâm)**: block_rating +10; khi_huyet_pct +6.6
- **The Way:** canonical=`thuong` · facet=`Xuyên Thấu (Piercing) / Trường Thương (Reach)` · unlocked=`thuong` · scripted=`none`
  - **Way `thuong` (Thương Đạo — Phá Quân):** The Spear — the Army-Breaker. Ward-bypassing thrusts, first-strike opening haste, ward-crushing charges, counter-thrust Spear Walls, and Dragon Combo strings. (theme_stats: `accuracy_pct, art_speed_pct, attack_pct, block_rating, crit_chance_pct, crit_damage_pct, evade_pct, khi_huyet_pct, pierce_pct, resist_pct, resist_pen_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `57517.3` (Global Rank `#25`, Realm Pct `50.0%`, vs Realm Median `0.999x`) · combat_proven=`True` · combat_strong=`False`
- **Kit Depth:** unlocked_arts=`10` · mechanic_arts=`10` · roles=`companion_summon, counter_state, debuff_status, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, counters, debuff, effects, empower, qi_restore, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`physical` (5 layers) · enabler_layers=`5` · coherence=`90.0%` (`18` matched / `2` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Physical · 5-layer synergy · 10 mechanic arts (7 roles) · 90% coherent · 50% realm Elo
- **Dead Scoped Mods:** `item:tx-pha-quan-spear:stack_effect_pct['kim', 'debuff']; tech:drawn-out-edge-canon:art_speed_pct['slow']`
- **Next Build Level Gaps (blocking BL9):** `lv9_combat_strong` (tactics): Strong combat payoff (realm_elo_pct >=65% OR elo_vs_median >=1.00 OR global_rank <=5) [realm_pct=50%, vs_med=0.999x, global=#25]

---

## #24 — Vệ Văn Cơ (衛文機) [`ve_van_co`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `ket_dan` (Kết Đan stage 0) · Age 220y · Sex `M` · Tier `A` · CL `8` / BL `8`
- **Name Gloss:** Letters and the loom of fate
- **Sect / Rank / Role:** Unaffiliated / Rogue | Rank: - | Role: A formation master for hire out of Tinh Hán Thành; Củng Tinh Quán's runaway, who sells the abbey's craft by the stone
- **Wants:** To be paid for the Cloud Bridge's outer ring, and to stand once more in Củng Tinh's armillary hall before he dies.
- **Secret:** The old wards around the Vạn Cốt Trủng are written in Củng Tinh's star-script, and their cornerstone carries his master's mark from 806: Thẩm Bắc Thần laid the barrow's wards for the Pivot after the war. They are failing on the side that faces the old field. Vệ would not be paid to unmake his master's work, and he has not written to ask why it was laid the way it was.
- **Authored Build Thesis (`build_note`):** The formation master for hire: his arrays travel with him and stand wherever he is paid to stand them.
- **Traits:** `personality`: Cautious: evade_pct +1.6; khi_huyet_pct -4; Pragmatic: mission_income_pct +3.4; cultivation_speed_pct -1; Diligent: mission_income_pct +3.4; healing_taken_pct -4.8 | `calling`: Formation master: formation_power_pct +1.2; escape_pct -1.2 | `upbringing`: Temple-raised: Grew up in a monastery or shrine; rites and fasting are second nature. (tam_ma_resist_pct +6) | `talent`: Brilliant (T2): Comprehension (ngộ tính) gift. (ngo_tinh +12; cultivation_speed_pct +3) | `path`: Array mind: Sees the world as lines and nodes; lays arrays without thinking. (formation_power_pct +8) | `lifestyle`: Go player: Plays weiqi; sees ten moves ahead in politics too. (formation_power_pct +3)

### 2. Stats & Foundation
- **Archetype:** `tran_su` · **Root Elements:** tho:74, kim:60 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:76, can_cot:52, than_hon:74, khi_van:56, dao_tam:62, mi_luc:54
- **Skills:** tran_phap:8

### 3. Techniques & Unlocked Combat Arts
- **MAIN `bowing-stars-canon`** — Bowing Stars Canon (Củng Tinh Kinh) (Tier 2, Layer 7/12) | Passives/Bonuses: defense_pct +10; linh_luc_pct +12; stack_effect_pct +14 [tho, debuff]; stack_duration_pct +16 [tho, debuff]; status_duration_pct +12 [curse]; linh_luc_regen_inc_pct +10; attack_pct +6 [tho] | Unlocks: `the-stars-bow, fixed-pole`
- **AUX_1 `armillary-array-canon`** — Armillary Array Canon (Tuyền Cơ Trận Kinh) (Tier 1, Layer 7/9) | Passives/Bonuses: than_thuc_pct +8; stack_duration_pct +15 [tho, debuff]; art_cost_pct -6 [formation]; attack_pct +5 [tho]; ward_efficiency_pct +5 | Unlocks: `ring-of-the-hour, the-handle-turns`
  - *Tech Effect* **The Twelve Hours (Thập Nhị Thời)**: Armillary Array Canon, passive art from layer 4 (authored wish d16): the armillary counts the fight in hours of 5 s, and each ring belongs to the hour it was laid. A ring deals 30 % more within its own hour. When rings of three different hours stand at once, the armillary turns: every ring is refreshed (Earth stacks refreshed and a fresh 12 s ring pulse joins), and each further hour beyond two adds 6 % more damage and 1 Slowed Time stack on the foe each second.
- **AUX_2 `loom-of-letters-array`** — Loom of Letters Array Canon (Văn Cơ Trận Kinh) (Tier 2, Layer 6/12) | Passives/Bonuses: than_thuc_pct +10; defense_pct +8; attack_pct +8 [formation]; art_cost_pct -8 [formation]; stack_effect_pct +12 [tho, debuff]; ward_efficiency_pct +8 | Unlocks: `relay-the-grid, walking-ward`
- **Unlocked Combat Arts (6 total):**
  - `the-stars-bow` (The Stars Bow (Chúng Tinh Củng), from `tech:bowing-stars-canon`) — `elem/earth` tags=[earth,formation,stance] cd=8s cost=0.04 c_art=0 | Mechs: states=[stars-bow,armillary-ring]; counters=[stars_bow]; triggers=[art_fired,art_fired,pulse,pulse,pulse,pulse]
    - *Rule:* Raises a slow field around you for 8 s (keeps Composed; counts as a Field). While it holds, the foe's soonest art waits 0.3 s (on rising and every 3 s), and each second the foe gains 1 Earth stack (8 s) and 1 Slowed Time stack (2 s).
  - `fixed-pole` (Fixed Pole (Định Cực), from `tech:bowing-stars-canon`) — `elem/earth` tags=[earth,heavy] cd=7s cost=0.04 c_art=2.3 | Mechs: debuff=2stk/8s; empower(1); counters=[pole_ready]; triggers=[pulse,pulse,evaded,art_fired,always,always]
    - *Rule:* A heavy Earth blow that lays 2 Earth stacks for 8 s. After 3 s Composed, your Earth arts deal more damage (L5 +25 and Fixed Pole hits half again as hard) and you gain 25 % timer resistance; it resets when you stop being Composed.
  - `ring-of-the-hour` (Ring of the Hour (Thời Hoàn), from `tech:armillary-array-canon`) — `elem/earth` tags=[earth,formation,seal] cd=5s cost=0.05 c_art=0 | Mechs: states=[armillary-ring,stars-bow]; counters=[ring]; triggers=[art_fired,art_fired,always,always,pulse,pulse]
    - *Rule:* Lays a ring array for 14 s (a Field and a ring charge in the current 5 s hour): you take 8 % less damage and the ring strikes for 0.4 Earth (Physical) damage each second. A second ring laid while the first stands doubles both (16 % less damage taken and two rings striking).
  - `the-handle-turns` (The Handle Turns (Bính Chuyển), from `tech:armillary-array-canon`) — `elem/earth` tags=[earth,formation] cd=6s cost=0.04 c_art=0 | Mechs: counters=[ring,stars_bow]; guards(1); triggers=[art_fired,art_fired,art_fired]
    - *Rule:* Rotates your laid arrays (requires a ring or The Stars Bow up): adds a ring in the current hour if a ring stands, resets The Stars Bow to 8 s if up, refreshes your Earth stacks on the foe, lays 1 Earth stack and delays the foe's soonest art by 0.3 s.
  - `relay-the-grid` (Relay the Grid (Trùng Bố), from `tech:loom-of-letters-array`) — `elem/earth` tags=[earth,formation,seal] cd=5s cost=0.04 c_art=1.5 | Mechs: debuff=2stk/8s; counters=[grid_laid]; triggers=[always,art_fired,art_fired]
    - *Rule:* Re-inks the star-script grid: deals Earth damage (1.5 c, 2 Earth stacks for 8 s); after the first cast in a fight, your formation arts cast faster (+60 % art speed) and each relay cuts 1.5 s off your longest-cooling art.
  - `walking-ward` (Walking Ward (Hành Trận), from `tech:loom-of-letters-array`) — `elem/earth` tags=[earth,formation,ward] cd=9s cost=0.04 c_art=0 | Mechs: states=[walking-ward-field,stars-bow,armillary-ring]; counters=[stars_bow,ring,walking_field,walking_refreshed]; triggers=[art_fired,art_fired,art_fired,art_fired,pulse,pulse,pulse,pulse]
    - *Rule:* Raises a walking formation ward (+14 % max-HP stance ward, sets a Composed Field with -12 % damage taken for 10 s if no Field stands) and, once a fight, refreshes your active array Field duration.

### 4. Gear & Artifact Sets
- **Named `mf-loom-of-letters-seal`** — Loom of Letters Seal (Văn Cơ Ấn) (G4, base `an`, el `tho`, fam `earth`) [unique, holder=ve_van_co(MATCH)] | Mods: attack_pct +18 [art]; stack_effect_pct +30 [tho, debuff]; ward_efficiency_pct +10; than_thuc_pct +4
  - *Item Effect* **Carried Array**: Loom of Letters Seal (Văn Cơ Ấn): a formation you have laid before in the same fight is laid again in half the time; once a fight, your array Field's duration is refreshed.
- **Named `mf-carried-array-flag`** — Flag of the Carried Array (Huề Trận Kỳ) (G3, base `ky`, el `tho`, fam `earth`) [unique, holder=ve_van_co(MATCH)] | Mods: stack_effect_pct +24 [tho, buff]; attack_pct +14 [tho]; than_thuc_pct +4; defense_pct +6
- **Named `mf-paid-shield`** — Shield of the Paid Stand (Thuê Thủ Thuẫn) (G3, base `thuan`, el `kim`, fam `metal`) [unique, holder=ve_van_co(MATCH)] | Mods: block_rating +18; khi_huyet_pct +12; defense_pct +8; resist_pct +100 [physical]
- **Artifact Sets (Active & Partial):**
  - **The Carried Array (Huề Trận Tam Bảo)** (`mf-carried-array`, 3/3 — COMPLETE) | Equipped: `mf-loom-of-letters-seal, mf-carried-array-flag, mf-paid-shield`
    - *Unlocked (2pc):* stack_effect_pct +10 [tho, buff]; block_rating +6
    - *Unlocked (3pc):* none | Effect **The Array Comes With Me (Trận Tùy Thân)**: The Carried Array (Huề Trận Tam Bảo), 3 pieces: your diagram is laid even in an ambush or a blind fight (paying its lay fuel, Formations rule 9) and is open at fight start; while your array Field is up, each hit on you is answered once by your array's damage, at most once a second.
    - *Set Story:* Seal, flag and shield of a runaway formation master: the seal he cut the year he left the abbey, the flag he copied from its pattern, the shield he bought with his first fee. Củng Tinh wants the flag back more than it wants him.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `tho` · **Targets (7):** 1 keystones, 6 notables
  - **KEYSTONE `3839` Earth Vein Tap (Địa Mạch Dẫn)**: formation_power_pct +25; linh_luc_regen_inc_pct +31.2 | Effect **Earth Vein Tap (Địa Mạch Dẫn)**: While your own formation stands, linh lực regeneration +50 % increased; with none, none. Closes: no linh lực regeneration while no formation of yours stands. | **CLOSES (Downside):** no linh lực regeneration while no formation of yours stands
  - `notable 3151` **Array Foundation (Trận Cơ)**: formation_power_pct +4; than_thuc_pct +3
  - `notable 3145` **Quicksand Array (Lưu Sa Trận)**: art_speed_pct +10 [formation]; attack_pct +6 [formation]
  - `notable 3236` **Array Gate (Trận Môn)**: attack_pct +6 [formation]; art_speed_pct +10 [formation]
  - `notable 3019` **Formation Within a Formation (Trận Trung Trận)**: formation_power_pct +2
  - `notable 3591` **Portable Cave Abode (Động Phủ Tùy Thân)**: formation_power_pct +2
  - `notable 4063` **Shield Formation (Thuẫn Trận)**: block_rating +10; artifact_defense_pct +6.6
- **The Way:** canonical=`tran_array` · facet=`Trận Pháp (Arrays) / Phù Lục (Talismans)` · unlocked=`tran_array` · scripted=`none`
  - **Way `tran_array` (Trận Đạo — Phong Thủy):** Arrays — Wind and Water. Linked dual formations, spirit-vein tapping, Talisman Sleeve barrages, reserved Ward Arrays, and Home Ground fortresses. (theme_stats: `attack_pct, cultivation_speed_pct, defense_pct, formation_power_pct, formation_upkeep_pct, health_regen_pct, herb_growth_pct, linh_luc_pct, linh_luc_regen_pct, resist_pct, talisman_ink_pct, talisman_power_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `36613.7` (Global Rank `#126`, Realm Pct `58.6%`, vs Realm Median `1.035x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`6` · mechanic_arts=`6` · roles=`companion_summon, counter_state, debuff_status, defense_guard, reserve_tempo, setup_combo, special_rule, strike` · distinct_mechanics=`counters, debuff, effects, empower, guards, states, statuses, summon`
- **Synergy & Coherence:** focal=`earth` (5 layers) · enabler_layers=`5` · coherence=`89.5%` (`17` matched / `2` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Earth · 5-layer synergy · 6 mechanic arts (8 roles) · 90% coherent · 59% realm Elo
- **Dead Scoped Mods:** `item:mf-carried-array-flag:stack_effect_pct['tho', 'buff']; set:mf-carried-array:stack_effect_pct['tho', 'buff']`
- **Next Build Level Gaps (blocking BL9):** `lv9_interactive_loop` (techniques): Deep interactive loop ((arts >=7 OR (arts >=6 & ward/reserve >=1)), combat_roles >=5, distinct_mechanics >=6) [arts=6 (wards+res=0), roles=8/5, dmech=8/6]

---

## #25 — Thôi Khinh Hồng (崔輕鴻) [`thoi_khinh_hong`] · Group: `mastercraft_lv8`

### 1. Character & Lore Context
- **Identity:** Realm `hoa_than` (Hóa Thần stage 1) · Age 1120y · Sex `F` · Tier `A` · CL `8` / BL `8`
- **Name Gloss:** Light as a wild goose (Lạc Thần Phú: phiên nhược kinh hồng)
- **Sect / Rank / Role:** Tùng Đào Cung (chinh/great; Palace of the Pine Waves) | Rank: retired_head | Role: Disciple of the founder; second head of Tùng Đào Cung (690-900), retired to the retreat at Thính Đào Nhãn; the sect's one Hóa Thần
- **Wants:** To hear the fifteenth layer of the Pine Wave canon before she dies, and to hand it to someone who can hold it without a war.
- **Secret:** Kỳ Tùng Ẩn did not die of old age. At Thiết Tỏa Quan in 508 Chung Hoài Cực's strike cracked his core (C105), and the wound ate his life for 180 years. He marched on the Cold Ford in 668 knowing he was dying, to leave the sect a coast, and Chung let it stand because he knew it too (C136). She retired in 900 because she could neither order a war to keep land taken that way nor order the sect to give it up.
- **Authored Build Thesis (`build_note`):** The pine that outlived its founder: endless slow regrowth, roots, and a goose's leap out of every killing blow.
- **Traits:** `personality`: Calm: qi_deviation_pct -2.4; status_resist_pct -6; Just: tam_ma_resist_pct +1.6; stealth -1.6; Devout: cultivation_speed_pct +1; mission_income_pct -3.4 | `calling`: Teacher: healing_pct +2.4; cultivation_speed_pct -0.5 | `gained`: Renowned: mi_luc +1.2; stealth -0.8; trigger: public_feat | `upbringing`: Village-born: Farm or fishing folk; plain, hardy, close to the land. (herb_growth_pct +5; khi_huyet_pct +2) | `talent`: Dao-hearted (T3): Dao heart (đạo tâm) gift: resists heart demons, holds through bottlenecks. (dao_tam +20; tam_ma_resist_pct +12); Vast-souled (T3): Soul (thần hồn) gift: senses far, resists the soul arts. (than_hon +20; soul_res_pct +12; than_thuc_pct +6) | `path`: Long-secluded: Spent decades in closed-door cultivation; deep, out of date, awkward. (cultivation_speed_pct +4; mi_luc -4) | `lifestyle`: Qin player: Plays the guqin; their music steadies or unsettles qi. (tam_ma_resist_pct +2; mi_luc +2)

### 2. Stats & Foundation
- **Archetype:** `phap_tu` · **Root Elements:** moc:92, thuy:74 · **Variant Roots:** none
- **Thiên Phú (6 stats):** ngo_tinh:86, can_cot:80, than_hon:80, khi_van:66, dao_tam:90, mi_luc:62
- **Skills:** none

### 3. Techniques & Unlocked Combat Arts
- **MAIN `pine-wave-true-canon`** — Pine Wave True Canon (Tùng Đào Chân Kinh) (Tier 3, Layer 14/15) | Passives/Bonuses: linh_luc_pct +16; khi_huyet_pct +12; lifespan_years +12; healing_pct +10; attack_pct +10 [moc]; attack_pct +8 [thuy]; stack_duration_pct +16 [moc, buff]; linh_luc_regen_inc_pct +12 | Unlocks: `second-spring, rooted-form, gathering-wave, ten-thousand-pines-answer, the-wave-comes-back`
  - *Tech Effect* **Answering Wave**: Pine Wave True Canon layer 4 passive art: each heal from your arts lays one Wood stack on the foe per 1 % of your health restored and gives you one Water stack.
- **AUX_1 `startled-goose-step`** — Startled Goose Step (Kinh Hồng Bộ) (Tier 2, Layer 12/12) | Passives/Bonuses: travel_speed_pct +12; khi_huyet_pct +10; evade_pct +6; art_speed_pct +8 [moc]; attack_pct +8 [moc]; health_regen_inc_pct +12 | Unlocks: `the-goose-rises-from-the-reeds, the-white-wolf-falls`
- **Unlocked Combat Arts (7 total):**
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
  - `the-goose-rises-from-the-reeds` (The Goose Rises from the Reeds (Hồng Khởi Lô Trung), from `tech:startled-goose-step`) — `elem/wood` tags=[wood,step,movement] cd=8s cost=0.04 c_art=0 | Mechs: counters=[goose_poise]; triggers=[art_fired,always,hit_landed,was_evaded]
    - *Rule:* Leap clear: grants 1 decoy so the foe's next direct hit misses (Combat R6 avoid budget) and gives your next damaging art +30 % damage.
  - `the-white-wolf-falls` (The White Wolf Falls (Bạch Lang Lạc), from `tech:startled-goose-step`) — `elem/wood` tags=[wood,heavy] cd=12s cost=0.09 c_art=2.7 | Mechs: debuff=3stk/6s; empower(1); statuses=[off_guard(2.0s)]; counters=[wolf_regrow]; triggers=[heal_restored,pulse]
    - *Rule:* Drops from above: deals heavy Wood damage, lays 3 Wood debuff stacks for 6 s and renders the foe Off-Guard for 2 s. While recent healing regrowth runs, in Rooted Form, or holding 4 Wood buff stacks, hits 35 % harder.

### 4. Gear & Artifact Sets
- **Named `td-wandering-dragon-sash`** — Wandering Dragon Sash (Du Long Thao) (G4, base `dao_bao`, el `phong`, fam `wind`) [unique, holder=thoi_khinh_hong(MATCH)] | Mods: evade_pct +10; art_speed_pct +8; status_resist_pct +10; khi_huyet_pct +8
  - *Item Effect* **Supple as a Swimming Dragon**: Wandering Dragon Sash: once every 15 s, when a single hit would take more than a tenth of your health, you slip half of it.
- **Named `td-startled-goose-pin`** — Startled Goose Hairpin (Kinh Hồng Trâm) (G4, base `cham`, el `moc`, fam `wood`) [unique, holder=thoi_khinh_hong(MATCH)] | Mods: health_regen_inc_pct +30; healing_pct +10; evade_pct +6; linh_luc_pct +10
- **Named `td-white-wolf-fang`** — White Wolf King's Fang (Bạch Lang Vương Nha) (G4, base `ngoc_boi`, el `moc`, fam `wood`) [unique, holder=thoi_khinh_hong(MATCH)] | Mods: attack_pct +20 [moc]; stack_effect_pct +24 [moc, debuff]; crit_chance_pct +5; khi_huyet_pct +10
  - *Item Effect* **The Pack Remembers**: White Wolf King's Fang: against a foe that cannot evade, your Wood damage ignores 15 % of their resistance.
- **Artifact Sets (Active & Partial):**
  - **Swan Goose and Swimming Dragon (Kinh Hồng Du Long)** (`td-goose-and-dragon`, 3/3 — COMPLETE) | Equipped: `td-wandering-dragon-sash, td-startled-goose-pin, td-white-wolf-fang`
    - *Unlocked (2pc):* khi_huyet_pct +8; evade_pct +4
    - *Unlocked (3pc):* none | Effect **Light as a Startled Goose**: Swan Goose and Swimming Dragon, full set: each time the Sash slips a blow, you regrow 4 % of your health over 4 s and the attacker cannot evade for 1 s.
    - *Set Story:* Not made together: the founder's sash of 200, the wolf king's tooth of 455 and the pin she cut in 900. She bound them with one cord the morning she retired, and they have answered one another since. All three are hers; the Thousand Roots Banner stays furled at Thính Đào Nhãn.

### 5. Đạo Đồ Tree & The Way
- **Tree Start:** `moc` · **Targets (6):** 2 keystones, 4 notables
  - **KEYSTONE `9002` Ageless Pine (Vạn Niên Tùng)**: health_regen_pct +2.52; khi_huyet_pct +41.6 | Effect **Ageless Pine (Vạn Niên Tùng)**: Your Wood buff stacks never fall off during a fight. Closes: Fire resistance -25. | **CLOSES (Downside):** Fire resistance −25 % (`resist_pct` [fire] −25)
  - **KEYSTONE `6619` Sun and Rain (Nhật Vũ)**: health_regen_inc_pct +83.3; linh_luc_regen_inc_pct +31.2 | Effect **Sun and Rain (Nhật Vũ)**: Your health regeneration also restores linh lực, at half the amount (as a share of each pool). Closes: maximum linh lực -30 %. | **CLOSES (Downside):** maximum linh lực -30 %
  - `notable 6169` **Pine Bark (Tùng Bì)**: can_cot +1.33; status_resist_pct +20 [poison]
  - `notable 6166` **Pine Strength (Tùng Lực)**: can_cot +1.66; khi_huyet_pct +5
  - `notable 6170` **Pine Needle Tea (Tùng Châm Trà)**: status_resist_pct +20 [poison]; health_regen_inc_pct +13.3
  - `notable 6252` **Thorn Hedge (Kinh Cức)**: block_rating +12; resist_pct +93 [physical] | Effect **Thorns (Đảo Thích)**: A blocked hit returns 30 % of the blocked amount to the attacker as physical damage, once per pulse.
- **The Way:** canonical=`vo_vi` · facet=`Thuận (Yielding) / Vô Vi Tâm (Non-Acting Heart)` · unlocked=`vo_vi` · scripted=`none`
  - **Way `vo_vi` (Vô Vi Đạo — Vô Vi Nhi Trị):** Non-Action — Rule by Not Acting. Stillness stacks from not casting, non-art passive amplification, yielding Force returns, soft dampening, and trigger immunity. (theme_stats: `attack_pct, block_rating, body_shield_pct, defense_pct, evade_pct, formation_power_pct, health_regen_pct, linh_luc_regen_pct, status_resist_pct, tam_ma_resist_pct, ward_efficiency_pct`)

### 6. Pass 2 Engine Diagnostics
- **Combat Performance:** Elo `109242.1` (Global Rank `#2`, Realm Pct `66.7%`, vs Realm Median `1.000x`) · combat_proven=`True` · combat_strong=`True`
- **Kit Depth:** unlocked_arts=`7` · mechanic_arts=`7` · roles=`companion_summon, counter_state, debuff_status, reserve_tempo, setup_combo, special_rule, strike, sustain_cleanse` · distinct_mechanics=`buff, counters, debuff, effects, empower, guards, heal, qi_restore, states, statuses, steps, summon`
- **Synergy & Coherence:** focal=`wood` (5 layers) · enabler_layers=`5` · coherence=`85.7%` (`6` matched / `1` dead) · only_tag_stripped=`0` · mimic_rating=`high`
- **Synergy Summary:** Wood · 5-layer synergy · 7 mechanic arts (8 roles) · 86% coherent · 67% realm Elo
- **Dead Scoped Mods:** `tech:pine-wave-true-canon:stack_duration_pct['moc', 'buff']`
- **Next Build Level Gaps (blocking BL9):** `lv9_deep_dao_do_mastery` (dao): Deep Đạo Đồ mastery (tree.targets >=7 AND (keystones >=2 OR (keystones >=1 & aux >=2))) [targets=6/7, keystones=2, aux=1]

---
