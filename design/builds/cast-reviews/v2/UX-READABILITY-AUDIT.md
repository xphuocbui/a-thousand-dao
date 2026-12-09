# v2 Player Readability, Build Clarity & Combat Telegraph Audit — *Ten Thousand Daos*

> **Status:** **FINAL (`n = 502`)** — **All `34 / 34` Waves (`502 / 502` Handcrafted Builds / `2,510` Unanchored Advisor Reviews)**  
> **Author:** `@ux-clarity-vet` (New-Player Advocate, Build Readability & Combat Telegraph UX Specialist)  
> **Ground-Truth Sources:** Every metric, rule-word count, silent-trap census, and build rank below is verified directly against `design/builds/cast-reviews/v2/compiled_reviews.json` and `design/builds/cast-reviews/v2/packets/all_packets_data.json` (cross-checked with `SCORING-CALIBRATION-AUDIT.md` and `LIVE-BUG-AND-LINTER-LEDGER.md`).  
> **Audience:** UI/UX programmers, combat designers, build authors, and the **9-Chair Scoring-System Redesign Roundtable**.

---

## Executive Summary — The Full `n = 502` Goldilocks Curve & Inverse Complexity Paradox

All five review advisors (Xianxia Lore, Game Master, Path of Exile, Slay the Spire, Auto-Battler) are hardcore genre veterans who can mentally simulate a 1,000-word skill sheet on sight. **Real players do not open a spreadsheet to play *Ten Thousand Daos*.** They glance at a build sheet for **10 seconds**—or watch three casts in combat—and ask two immediate questions:

1. *"What is this cultivator doing to me, and how do I play around it?"*
2. *"If I copy this build, will it actually work the way its tooltips promise?"*

Across **all `502` handcrafted builds (`w01–w34`)**, completing the lower-realm `w23–w34` cast reveals the **true shape of build readability**—a razor-sharp **Goldilocks Curve** (`3–7` active arts peaking at `4–7`, collapsing at *both* under-built `1–2` art stubs AND bloated `8+` art soup) that exposes an even deeper indictment of legacy `build_level`: **as builds cross `8+` arts and plunge into `30–40%` Grade D failure, legacy `build_level` marches blindly UPWARD to its all-time high (`7.23`)!**

| Active Art Count | Builds (`n`) | Mean Composite | Lore | GM | PoE | StS | AB | Mean `build_level` | Mean Rule Words | Mean Rule Clauses | Mean Realm Elo% | S/A Rate | Grade D Rate |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **1–2 arts** *(stub floor)* | 31 | 5.22 | 6.77 | 5.13 | 4.52 | 4.82 | 4.85 | 4.00 | 85 | 2.3 | 44.3% | 6.5% (2) | 45.2% (14) |
| **3 arts** | 63 | 6.15 | 7.25 | 6.06 | 5.57 | 6.02 | 5.86 | **4.52** | 162 | 4.0 | 55.2% | 19.0% (12) | 23.8% (15) |
| *Combined `1–3 arts`* | *94* | *5.84* | *7.09* | *5.76* | *5.22* | *5.63* | *5.53* | *4.35* | *137* | *3.5* | *51.6%* | *14.9% (14)* | *30.9% (29)* |
| **4–5 arts** *(lean sweet spot)* | **150** | **6.59** | 7.17 | 6.43 | 6.27 | 6.59 | 6.49 | **5.23** | **265** | **5.5** | **62.4%** | **24.0%** (36) | **16.0%** (24) |
| **6–7 arts** *(peak depth)* | **154** | **6.69** | **7.30** | **6.57** | **6.43** | **6.62** | **6.53** | 6.22 | **404** | **8.2** | **63.5%** | **27.3%** (42) | **14.9%** (23) |
| **8–9 arts** *(bloat cliff)* | 69 | **5.91** | 6.42 | 5.83 | 5.87 | 5.74 | 5.70 | 6.70 | 561 | 10.4 | 47.3% | **8.7%** (6) | **30.4%** (21) |
| **10+ arts** *(soup collapse)* | 35 | **5.55** | 6.37 | 5.66 | 5.34 | **4.99** | 5.40 | **7.23** *(highest!)* | **800** | **16.4** | 52.4% | 17.1% (6) | **40.0%** (14) |

*(Note why `1–3 arts` shifted from `7.20` at `n = 330` to `5.84` at `n = 502`: waves `w25–w34` introduced dozens of `BL 4` Luyện Khí / Trúc Cơ 1–2 art stubs like `gia_chi_lo` `#501` [1 zero-damage movement art] and `kim_tich_phuc` `#499` [1 Tier-0 art]. Yet whenever a `2–5` art kit actually closes its loop, it dominates the entire game: **`50` of the `104` S/A builds in the entire 502-build cast (`48.1%`!) have `<= 5` arts**—including **`#2` `ham_tan_chung` (`9.50`, 3 arts)**, **`#3` `cung_mac_suong` (`9.30`, 4 arts, `BL 4`!)**, **`#7` `duong_hao_vu` (`9.10`, 3 arts)**, **`#8` `luc_thuong_lam` (`9.10`, 4 arts, `BL 4`!)**, **`#9` `la_tu_vi` (`9.00`, 5 arts)**, **`#11` `bao_te_hai` (`9.00`, 4 arts, `BL 4`!)**, and **`#12` `vu_ngo_dong` (`9.00`, 5 arts, `BL 4`!)**!)*

The exact same cliff holds on **Keystone stacking across all `502` builds**:
- **0 Keystones (`n = 388`):** Mean Composite `6.26` · Mean `BL 5.28` · `308` rule words · `18.8%` S/A (`73`) · `22.7%` D
- **1 Keystone (`n = 91`):** Mean Composite **`6.70`** *(clear peak!)* · Mean `BL 7.02` · `483` rule words · **`28.6%` S/A (`26`)** · `16.5%` D
- **2 Keystones (`n = 10`):** Mean Composite `6.38` · Mean `BL 8.00` *(highest `BL`!)* · `706` rule words · `10.0%` S/A (`1`) · `10.0%` D
- **3+ Keystones (`n = 13`):** Mean Composite **`5.33`** (**`-1.37` collapse**, **`53.8%` Grade D (`7/13`)!**) · Mean `BL 7.54` · **`836` rule words**

**Headline UX Verdict (`n = 502`):** **Nine of the Top 12 builds in the entire 502-build game have `3–6` active arts**—yet legacy `build_level` buried **five of those Top 12 at `BL 4` or `BL 5 / trap`**, while promoting broken `10–12` art soup (`to_duong_chi` `2.60`, `la_trung_tin` `2.80`, `duong_minh_chinh` `3.20`) to **`BL 7`**! Players love deep, tight loops (`2–7` arts, `<= 450` words, `0–1` Keystone); they hate **silent self-sabotage** and **800-word spreadsheet soup**.

---

## Part 1: The "10-Second Graspability" Taxonomy (`w01–w34`, `n = 502`)

### 1.1 The Five Laws of 10-Second Graspability

Distilled from all **`50` lean S/A builds (`<= 5` arts)** and the cleanest `6–7` art masterpieces across all `502` characters:

1. **One-Sentence Mental Model:** The entire bar resolves to one vivid verb loop (*"Every 4th Ice stack drops Heavy Breath to double my freeze"*, *"Spend divine sense on Lance to refund mana on Bell"*, *"Never strike first—bank overhealing into Green Wood wrath"*, *"Ring bells until the room rings itself"*).
2. **Bounded Reading Budget (`2–6` arts, `<= 450` active rule words, `<= 1` Keystone):** A player can read every card on the bar before the match starts without scrolling—while still having a real win condition (avoiding `1`-art stubs).
3. **Visible Cause → Immediate Effect:** Each cast visibly moves a bar, notch, stack, or clock on the very next beat—never buried inside a 4-layer cross-canon tag interaction.
4. **Zero Silent Cancellation:** Every equipped piece pulls in the same direction. Nothing secretly zeros a stat, strips an art, poaches an empower charge, or wipes a streak counter.
5. **Readable Counterplay Affordance:** Fighting the NPC *teaches* the player the build's loop without opening the character sheet (break the Canopy, bring Fire against Granary's `-25%` weakness, apply `Withering` against overheal wrath, dodge the heavy cut, or snap threads with `[heavy]`/`[slow]`).

---

### 1.2 Gold-Standard Readable Masterpieces (`w01–w34` Complete Hall of Fame)

These **22 north-star builds** span every realm from Luyện Khí to Nguyên Anh and prove a build can be unforgettable in **under 10 seconds**:

| Build (`cast_id`) | Wave / Realm | Final Rank & Score | Arts | Words | KS | Legacy `BL` / `mimic` | The 10-Second Pitch & **WHY It Reads So Cleanly** |
|---|---|---|---:|---:|---:|---|---|
| **Yến Bội Ngọc** (`yen_boi_ngoc`) | `w11` · Kết Đan s1 | **#001** (`9.50`, **S**) | 6 | 422 | 0 | `BL 7` / `solid` | **6-art reactive bell symphony.** Pure Metal `[bell]`/`[song]` unity (`0.0` spread): every enemy move, dodge, or strike rings back until `The Bell That Rings Itself` tolls autonomously. |
| **Hám Tàn Chung** (`ham_tan_chung`) | `w14` · Kết Đan s2 | **#002** (`9.50`, **S**) | **3** | 300 | 0 | `BL 6` / `partial` | **3-art Soul-bell tragedy.** `Soul-Ledger Chime` + `Tolling Bell` + `Lamp-Oil Lance` + 3pc `Pedlar's Pack` (self-chimes at 75/50/25% HP). Zero fluff, haunting RPG storytelling. |
| **Cung Mặc Sương** (`cung_mac_suong`) | `w28` · Trúc Cơ s2 | **#003** (`9.30`, **S**) | **4** | **255** | 0 | **`BL 4`!!** / `partial` | **4-art Go-stones Ice-Curse masterpiece (`16/16` matched, `0` dead).** `Black and White Stones`' Hidden Half turns every 4th Ice stack into a `Heavy Breath` curse (`92.8%` Elo). Criminal `BL 4` false negative! |
| **Ngu Lam Sơn** (`ngu_lam_son`) | `w19` · Nguyên Anh s2 | **#006** (`9.20`, **S**) | 7 | 457 | 0 | **`BL 5` / `trap`!** | **Pacifist Grand Patriarch.** *"Never strikes first"*: `Empty Mountain's Answer` + `No One Is Seen` turns every drop of overhealing into unavoidable stored Green Wood wrath (`0` KS!). |
| **Dương Hảo Vũ** (`duong_hao_vu`) | `w15` · Kết Đan s1 | **#007** (`9.10`, **S**) | **3** | 277 | 1 | `BL 6` / `partial` | **3-art eternal-rain clock.** Honestly solves `Ageless Pine` via heal-generated Wood buffs + 3pc `The Grain Rain` (10s opening → eternal self-sacrificing storm). |
| **Lục Thương Lẫm** (`luc_thuong_lam`) | `w25` · Kết Đan s0 | **#008** (`9.10`, **S**) | **4** | 330 | 1 | **`BL 4`!!** / `partial` | **4-art Granary attrition boss (`0/5` dead).** `Verdant Cycle` + 3pc `The Granary` + `Ageless Pine` with a crystal-clear, lore-perfect **`-25%` Fire weakness** ("bring Fire to burn the granary!"). |
| **La Tử Vi** (`la_tu_vi`) | `w07` · Trúc Cơ s2 | **#009** (`9.00`, **S**) | **5** | 294 | 0 | `BL 7` / `solid` | **5-art sealed-furnace puzzle.** `Spread the Canopy` keeps debuffs infinitely refreshed until `Lift the Lid` blows (`0.0` spread). Textbook *"break the Canopy or boil."* |
| **Bào Tế Hải** (`bao_te_hai`) | `w25` · Kết Đan s0 | **#011** (`9.00`, **S**) | **4** | 306 | 0 | **`BL 4`!!** / `partial` | **4-art naval fortress (`0/6` dead).** `Heavy Keel`'s Composed delay-immunity feeds `Ride Out the Storm` Qi regen straight into `Brimming Cup` overflow + `Swelling Tide Palm`. |
| **Vu Ngô Đồng** (`vu_ngo_dong`) | `w25` · Kết Đan s2 | **#012** (`9.00`, **S**) | **5** | 420 | 0 | **`BL 4`!!** / `partial` | **5-art Phoenix Court elder (`0/10` dead).** Two fire birds accelerate `Five-Colour Plumage` cycles while `Ashen Phoenix Fan` refreshes endless Burn *(just add `[fan]` to `Ash-Feather Gale`)*. |
| **Viên Cô Yên** (`vien_co_yen`) | `w14` · Trúc Cơ s2 | `#018` (`8.70`, **A**) | **3** | **187** | 0 | `BL 6` / `partial` | **3-art desert-guard riposte.** `Hold the Sand` + `Iron Hide` + `Answering Cut` + 2pc `Father's Road`. Instant visual loop in just `187` words. |
| **Tào Mộ Tử** (`tao_mo_tu`) | `w12` · Trúc Cơ s2 | `#022` (`8.60`, **A**) | 6 | 453 | 0 | `BL 7` / `solid` | **Two-phase 20s dusk alchemist.** Honest stats, `0` Keystones, cleanly cleaved into two acts by his 20s `Evening Glow` dusk clock. |
| **Phó Cương Đẩu** (`pho_cuong_dau`) | `w21` · Trúc Cơ s2 | `#024` (`8.60`, **A**) | **5** | 301 | 0 | **`BL 5`** / `partial` | **5-art armillary clockwork (`11/11` matched).** `The Twelve Hours` rings + Composed `Fixed Pole` in a fair `79.4%` astronomical puzzle. |
| **Dư Chúc Nhi** (`du_chuc_nhi`) | `w27` · Luyện Khí s1 | `#026` (`8.60`, **A**) | **4** | 333 | 0 | **`BL 4`!!** / `partial` | **4-art model starter Fire-fist (`11/11` matched, `67.2%` LK).** `Red Sun` + `Scorch Fist` + `Thawing Brazier` Ice-eating heal—ideal early-game teaching duel! |
| **Phí Thoa Y** (`phi_thoa_y`) | `w19` · Kết Đan s2 | `#032` (`8.50`, **A**) | **4** | 309 | 0 | **`BL 5`** / `partial` | **4-art weatherproof guide.** `Walk Slowly` (5-stack bonk/cleanse) + lit-lamp evade regen + `One Straw Cape` (`94.4%` Kết Đan). |
| **Tiêu Vấn Phong** (`tieu_van_phong`) | `w18` · Trúc Cơ s1 | `#037` (`8.40`, **A**) | **3** | **103** | 1 | `BL 6` / `partial` | **Shortest elite read across all 502 builds (`103` words!) & FIRST clean `Keen Edge` solver.** `Ask` → `The Silent Place` → `The Blade Answers` (`11/11` matched, `0` wasted block). |
| **Hà Tĩnh Cần** (`ha_tinh_can`) | `w22` · Trúc Cơ s2 | `#039` (`8.40`, **A**) | **3** | 220 | 0 | **`BL 5`** / `partial` | **3 zero-attack rain rites (`0/4` dead).** Gentle healing ticks become unstoppable `Water Wears the Stone` erosion on a frail `can_cot: 36` hermit. |
| **Ứng Lê Âm** (`ung_le_am`) | `w29` · Trúc Cơ s1 | `#041` (`8.40`, **A**) | 6 | 353 | 0 | **`BL 4`!!** / `partial` | **6-art cross-canon frost sword (`14/14` matched, `80.0%` Elo).** `Eighth-Month Snow` coexists cleanly with `Deep Winter`, punishing Pressing foes into `One Branch of Pear`. |
| **Lâm Dã Hạc** (`lam_da_hac`) | `w21` · Trúc Cơ s1 | `#049` (`8.30`, **A**) | **5** | 371 | 0 | **`BL 5` / `trap`!** | **5-art 1-HP comeback brawler.** HP-paying `Marrow Tithe` & `Bulwark Knuckle` feed `Will Not Fall`'s 1-HP full-shield surge (`92.7%` Trúc Cơ). |
| **Chúc Dư Âm** (`chuc_du_am`) | `w34` · Luyện Khí s2 | `#050` (`8.30`, **A**) | **2** | **190** | 0 | **`BL 4`!!** / `partial` | **Cleanest 2-art closed loop in the entire 502-build cast (`85.3%` LK)!** Dual-resource `linh lực` ↔ `thần thức` feedback: `Lamp-Oil Lance` spends divine sense (`than_hon: 80`) to refund mana on `Tolling Bell Requiem` while scaling uncapped `Tolls` (`0` dead mods). |
| **Cát Đoán Nhạc** (`cat_doan_nhac`) | `w18` · Trúc Cơ s2 | `#053` (`8.20`, **A**) | **4** | **195** | 0 | `BL 6` / `partial` | **4-art cold-iron anvil (`0/6` dead).** `Iron Hide` block-quench → `Sundered` → `+120%` `Ninth Blow`. |
| **Bàng Lãnh Tôi** (`bang_lanh_toi`) | `w29` · Trúc Cơ s2 | `#072` (`8.10`, **A**) | **3** | **191** | 0 | **`BL 4`!!** / `partial` | **3-art blacksmith forge (`0/6` dead, `84.0%` Elo).** `River Tongs` block → `Brittle` → `Sundered` → 9th-hit `+120%` sledgehammer. |
| **Bào Thính Triều** (`bao_thinh_trieu`) | `w34` · Luyện Khí s2 | `#079` (`8.00`, **A**) | **3** | **152** | 0 | **`BL 4`!!** / `partial` | **3-art early-realm stance-dance (`0/1` dead, `97.7%` LK).** `Deep Lake Stance` charges Tide → `Gathering Wave` crests → `Anchor Drop` delivers banked surges on exit! |

**Additional Notable Readable Gems (`w01–w34`):** `cu_van_ly` (`w31`, `#060`, `8.20`, `BL 4`, clean beast-bonded crane-evasion loop `0/7` dead), `lam_chieu_loan` (`w10`, `#064`, `8.10`, 4-art bell wire), `ta_thanh_loan` (`w03`, `8.60`, 3 arts, `178`w), `bac_hai_am` (`w14`, `8.80`, 5 arts, 50% tide), `thieu_ngan_hong` (`w22`, `8.20`, 5 arts, `10/10` Canopy furnace), `bao_nham_tinh` (`w20`, `8.10`, `BL 5`, instant-read 6-art Wood-grafting loop—noting `2.55x` Trúc Cơ Elo proves readability ≠ balance), `doi_liet_cuong` (`w33`, `7.10`, `BL 4`, super readable `+400` Fire-resist self-burn Righteous Fire juggernaut!).

> **Shocking `n = 502` False-Negative Tally:** Across ALL **`50` lean S/A builds (`<= 5` arts, `comp >= 7.8`)**, **`40 / 50` (`80.0%`!) are capped at `BL <= 6`**, **`21 / 50` (`42.0%`!) are capped at `BL <= 5`**—including **FOUR S-tier `9.0–9.3` masterpieces trapped at `BL 4` (`cung_mac_suong` `#003`, `luc_thuong_lam` `#008`, `bao_te_hai` `#011`, `vu_ngo_dong` `#012`)**—and **SIX S/A builds (`ngu_lam_son` `#006` `9.20`, `thieu_thanh_dai` `8.60`, `lam_da_hac` `8.30`, `quyen_thanh_lam` `8.20`, `nhac_chinh_hanh` `8.20`, `muc_tan_vu` `7.90`) are branded `BL 5 / mimic = trap`!**

---

### 1.3 Cognitive Overload & Invisible-UX Traps (`w01–w34`, `n = 502`)

Across all `502` builds, **nine recurring invisible-UX failure archetypes** leave players staring at the screen asking *"Why did my build stop working?"*:

#### Trap 1: 10–13 Art "Rule-Book Soup" & Multi-Keystone Overload (`35` builds `>= 10` arts; `13` builds `>= 3` Keystones)
- **What the player sees:** **`800–1,075` words across `16–29` rule clauses** (`40.0%` Grade D, StS mean `4.99`). Filler arts clog cooldowns and starve the actual engine.
- **Worst offenders:** `to_duong_chi` (`w03`, `#495`, `2.60`, 12 arts, 4 KS, `1,048`w, `BL 7`), `duong_minh_chinh` (`w05`, `3.20`, 12 arts, 3 KS, `1,044`w, `BL 7`), `la_trung_tin` (`w05`, `#492`, `2.80`, 12 arts, 3 KS, `915`w, `BL 7`), `lu_tan_ha` (`w17`, `2.80`, 10 arts + `+14%` healing tree with **0 heals**!), `luc_tien_phong` (`w12`, `3.90`, 11 arts), `tuong_lau_thanh` (`w17`, `4.30`, 11 arts), `giang_vong_pham` (8-art bloat).
- **Earned Boss Complexity Contrast:** `quan_hoai_son` (`w01`, `8.70`, 12 arts, 5 KS, `1,075`w) and `le_tieu_hon` (`w04`, `8.40`, 13 arts, 0 KS) show late-game Nguyên Anh bosses *can* justify high density—**ONLY** with zero self-contradiction and unmistakable HUD telegraphs.

#### Trap 2: Hidden `only_tag` Compile-Time Art Deletion (`4` builds)
- `Ten Thousand Swords Return` (`only_tag: sword`) silently strips non-sword arts at combat start without graying them out on the sheet: `to_duong_chi` (**8/12** stripped incl. entire Tier 3 Main Canon), `co_da_lan` (**6/11**), `thang_vo_ta` (**3/9**), `tu_khong_hac_nien` (**2/6**).

#### Trap 3: Silent Keystone Stat Erasure & Self-Sabotage (`Keen Edge`, `Heaven's Eye`, `Layered Earth`, `Boundless Sea`, `Immovable Mountain`, `Open Sky`, `Still Water`)
- **`#502` Dead-Last Build in the Entire Game — `trinh_quang_chieu` (`w18`, `1.90`, `0.5%` Kết Đan):** `Heaven's Eye` (`5` builds total) has **0 Light arts, 0 `Exposed`, and non-critting `weigh-the-heart`**, wastes `4/4` `[light]` nodes (`+55.5%`), AND **silently cuts his own `Boundary Stele` / `Bastion Reprisal` wards by `-30%`**!
- **Mutual Annihilation & Block Suicide (`20` `Keen Edge` builds):** `la_trung_tin` (`2.80`, `Keen Edge` + `Layered Earth` = **0 block AND 0 evade**!), `nguy_thiet_luat` (`3.20`, erases **`+107` block**!), `van_tu_khe` / `tan_dinh_hanh` (`+83.3%` crit dmg on `0%` crit + un-crittable `Weigh the Heart`).
- **Invisible `Boundless Sea` OOM Wall (`2` builds):** `mac_van_thu` (`w16`, `#498`, `2.50`, `1.0%` Kết Đan) silently freezes passive Qi regen on a heavy mana bar; `bui_phieu_binh` (`w05`) wastes `+23%` Qi-regen gear.
- **Silent `-30%` Gear / `-50%` Heal / Speed Cuts:** `Open Sky` (`3` builds on full 3-item bars), `Still Water` (`4` builds), `Immovable Mountain` (`4` builds).

#### Trap 4: Epidemic of Silent Streak-Wipers, Pan-Emptiers, Sequence Resets & Mode Lockouts (`n = 502`)
- **`Dipper Handle` (`the-handle-points-east`) — `10 OF 11 BUILDS (90.9%!)` SILENTLY WIPED!** Only `thich_minh_thu` (`w13`) is clean. All **ten** others (`chu_binh_quan`, `ta_khac_thach`, `nhiem_thua_nghiep`, `khuong_truc_kiem`, `hoang_phu_tich`, `mac_kinh_trap`, `cuu_bat_ngu`, `loc_bat_quy`, `phong_bach_ke`, `tu_tri_tiet`) carry untyped base weapon arts (`2s Flying Sword Strike`, `2.5s Fan Gust`, `5s Seal Slam` even on `el: kim` weapons!) or non-Metal arts that **silently wipe their 7-star counter back to 0**!
- **Pan-Emptying & No-Hit-Rule Breakers (`w30–w33`):** `doan_moc_thinh` (`w33`, `4.50`, `12.0%` Elo — `2.5s Fan Gust` constantly empties her own `Counterweight Palm` Earth/Metal pans!); `au_duong_kien` (`w31`, `4.40`) & `khuc_liet_duong` (`w30`, `5.40`) let `2.0s Flying Sword Strike` silently break `Serve a Term`'s *"landed no art hit"* rule!
- **`[song]` Resetting `remnant-next-movement` (`4` builds):** `lo_van_khanh` (`w16`, `3.80`, `8.1%` Elo), `to_cam_loan`, `lien_thieu_nghi`, `hoa_trieu_duong`.
- **`[movement]` / Spam Breaking `Composed` (`147 / 502` = `29.3%` of cast use `Composed`!) & Wait-3s Canons:** `lieu_ngu_ca` (`w16`, `Hidden Fragrance` `[movement]`), `huong_thiet_lan` (`w33`, `2s Flying Sword Strike` breaking `Bar the Gate`'s Composed guard), `ton_tuyet_bich` (`w22`, 7 attacks starving *"Waits, then one cut"*), `nhiep_minh_tien`, `dam_tung_lai`, `han_truy_phong`.
- **Silent Mode Self-Disable & Self-Silence:** `yen_thinh_dang` (`w20`, `4.00`, Wall-mode `Bind the Flame` silently disables own `Lamp Flares` on 5 zero-damage arts, alongside `on_thu_dang` & `chan_dinh_lan`); `cu_dong_moc` (`w19`, `4.30`, `9.6%` Elo, `Held Rest` + `Marching Dirge` self-silence loop); `pho_am_huong` (`w10`, `Heart in the Jade Vessel` locks out 4 Ice swords).

#### Trap 5: Impossible Math Windows & Cooldown-vs-Duration Deadlocks (`w01–w34`)
- **NEW `w26` Horror — `van_nhan_huong` (`w26`, `6.10`, `28.2%` Elo, `0/0` dead mods):** `The Reader's Pair` (`Read Aloud`) requires **3 Soul casts inside a `6.0s` window**—yet he owns only ONE `3.0s`-CD Soul art (`Lamp-Oil Lance`), slowed by `-4%` `Scarred Meridians` to **`3.12s` × 2 intervals = `6.24s > 6.0s`**, making his signature set **mathematically unreachable by 0.24 seconds** with ZERO UI warning!
- **`The Pot Is Finished` (`3` builds):** `6.0s` Water buff expires `2.0s` before its own `8.0s` posture ends, guaranteeing self-explosion (`tan_tuyet_than` `8.6%`, `chu_xich_thiet`, `dong_hong_lo`).
- **Cooldown Longer Than Own Growth Cutoff:** `lieu_da_thai` (`w18`) & `tien_kho_dang` (`w24`) — `5.0s` CD `A Branch in Spring` misses its own `4.0s` growth cutoff!
- **Impossible Streak:** `cong_ton_duan` (`w10`, `13.6%` Elo) needs `5` consecutive sword hits with ONE `9s`-CD sword art in an 8-art bar.

#### Trap 6: `Add a Voice` HP-vs-Soul Catch-22, `0-c_art` Echo Stalls & `0-Damage` Floors (`n = 502`)
- **`Add a Voice` HP-Threshold Catch-22 (`4 OF 5 BUILDS BROKEN!`):** `bao_thu_xuong` (`w16`, `7.6%`), `tham_tho_bich` (`w30`, `5.20`), `co_ky_am` (`w33`, `4.70`, `25.8%`), and **`on_tich_nhai` (`w33`, `#500`, `2.20`, `7.8%` Elo, `0` matched / `5` dead mods!)** deal pure `c_art = 0` Soul damage while `Add a Voice` ONLY triggers on enemy **HP** 80/60/40/20% drops—completely deadlocking their Chorus!
- **`Cloud in the Pool` Echo Stalls (`5` builds):** `me_phu_van`, `tan_dao_anh`, `diep_to_quyen`, `doi_kim_truc`, `cu_luc_truc` pair *"copies next 2 damaging arts at 50%"* with `0` `c_art > 0` arts!
- **Literal `0-Damage` & `1-Art` Stub Floors (`w30–w34`):**
  - **`#501` `gia_chi_lo` (`w34`, `2.20`, `22.2%` LK):** Compiles with **literally ONE zero-damage movement art** (`Lighter Than a Horse`, `c_art = 0`), zero weapons, and 2 dead `[moc]` mods!
  - **`#499` `kim_tich_phuc` (`w32`, `2.40`):** Trúc Cơ s2 compiling with **1 Tier-0 art**, zero weapons, and `+12%` healing potency with `0` heals!
  - **`luc_ke_dien` (`w30`, `4.50`):** Signature `Opened Granary` fires **once per fight**, leaving him spamming plain `gourd-spout` forever.
  - **`mat_thu_ninh` (`w30`, `#474`, `3.90`):** Heartbreaking unique `Mother's Lamp` inflicts a **pure-penalty `-6% HP` drain with zero combat payoff**, paired with 3 dead `[talisman]` notables and an off-fantasy generic battle-axe (`mountain-cleave`)!

#### Trap 7: Tag Decapitations, Root-Locks, Unique Weapons With `0` Matching Arts & Missing Pills
- **Hall-of-Fame `7`-Dead-Mod Archery Tag Disaster — `sam_van_nuong` (`w33`, `#453`, `4.40`, `18.9%` Elo):** Her awesome 3-art `Hunter's Reach Canon` (`Pinning Arrow` → `Nocked Arrow` → `Coiling Thrust`) is untyped `phys/-`, so ALL FOUR notables (`Taut String`, `Drawn Bow`, `Wolf-Tooth Arrow` `[kim]`, `Millstone` `[tho, slow]`) AND her unique `Snare-Wire Coins` brick **7 scoped mods**!
- **Extreme Dead-Mod & Bio-Contradiction Casualties (`192 / 502` = `38.2%` carry dead scoped mods!):** `nhieu_ha_loi` (`w27`, `3.00`, **9/11 dead mods**!), `hinh_lac_nhan` (`w21`, `4.50`, unique `Grey-Walk Sword` + 2pc `Breath Held` + 6 dead `[sword]` mods with **0 `[sword]` arts**!), `doi_tam_nuong` (`w31`, 0-needle 2pc set), `vuu_chuoc_kim` (`w17`, 3/4 Thunder-Hammer notables lost to `[heavy]` vs `[slow]`), `huong_thiet_lan` (`w33`, `Frost Seed` `[bang]` on a *"no Ice"* bio!), `quan_than_ngon` (`w34`, rigid root-gate forcing a clerk onto `Mountain Heart Canon`), `14` Thunder root-locked builds (`loi < 40`), and **`9` `pill-smoke` builds** missing a pre-loaded NPC combat pill.

#### Trap 8: Silent Charge-Poaching by `1.0–1.4s` Quick Spammers
- `tien_ngu_phan` (`w22`, `1.0s Coin Shot` steals `Third Price` before `8s Hammer Price`), `tieu_van_phong` (`w18`, `1.4s Ask` snipes `The Silent Place` before `7.2s The Blade Answers`), and `on_song_ngoc` (`w34`, `3.00`, `5.5%` Elo — `1.0s Coin Shot` wastes `Assay`'s guaranteed crit on `0%` crit multi!).

#### Trap 9: The "Phantom Tree / `0`-Dead-Mod Spreadsheet Illusion"
Legacy `scoped_mods_dead == 0` misses **entire dead skill trees** when modifiers aren't tag-scoped:
- **NEW `w32` Poster Child — `giai_van_tieu` (`w32`, `#482`, `3.30`, `36.7%` Elo):** Displays **`0` dead mods / `6` matched**, yet **ALL FOUR Đạo Đồ notables AND his `Beast-bonded` trait are 100% dead** because the *"Master of the post birds"* owns **`owned_beasts: []`**!
- **Dead Unscoped Healing & Zero-`c_art` Attack Trees:** `phuong_lo_hoa` (`w33`, `+16% healing_pct`, 0 heals), `mong_thuy_huong` (`w34`, `+20.8% healing_pct`, 0 heals), `lu_tan_ha` (`w17`, `+14% healing_pct`, 0 heals), `kim_tich_phuc` (`w32`, `+12% healing_pct`, 0 heals), `nhiep_co_dang` (`w32`, `+12%` Earth attack matching a `c_art = 0` field!).
- **Classic `0`-Dead-Mod Live Bricks:** `cong_ton_duan` (`21/0`, `13.6%`), `khuc_thanh_dien` (`21/0`, `22.9%`), `pho_am_huong` (`20/0`, `32.8%`), `bien_chan_loi` (`25/0`, `5.0%`), `cuu_bat_ngu` (`8/0`, 4-way self-brick), `van_nhan_huong` (`0/0`, `6.24s > 6.0s` impossible window).

---

## Part 2: Combat Telegraph & Sheet-UX Requirements (Top 10 Highest-Impact UI Fixes)

Shipping **these 10 concrete UI/HUD features**—five **Build-Sheet Pre-Flight Guards** and five **Live Combat HUD Telegraphs**—eliminates ~90% of player confusion across all `502` builds without simplifying a single combat mechanic.

### A. Character & Build-Sheet Pre-Flight Warnings (Catch Silent Traps *Before* Clicking Fight)

#### UI Fix #1 — Red/Amber "Keystone Override" Strikethroughs & `only_tag` Card Slashes
- **Blast Radius (`n = 502`):** `20` `Keen Edge`, `10` `Layered Earth`, `5` `Heaven's Eye`, `4` `Immovable Mountain`, `4` `Still Water`, `3` `Open Sky`, `2` `Boundless Sea`, `4` `only_tag` strips (`trinh_quang_chieu` `#502`, `mac_van_thu` `#498`, `to_duong_chi` `#495`, `la_trung_tin` `#492`, `nguy_thiet_luat`).
- **Concrete UI Fix:** Render any Keystone-closed or Keystone-taxed stat in **amber/red strikethrough** (`Block Rating: 107 → 0 — Disabled by Keen Edge`; `Ward Strength: -30% — Heaven's Eye with 0 Exposed/Light`; `Passive Qi Regen: 0/s — Boundless Sea`). Dim `only_tag`-stripped art cards to 35% opacity with a red slash (`STRIPPED IN COMBAT — missing [sword]`) and top bar counter (`4 / 12 Arts Active`).

#### UI Fix #2 — Red Padlock Badges for Variant-Root Gates & `0-Damage` Bar Alerts
- **Blast Radius (`n = 502`):** `14` Thunder root-locked builds (`loi < 40`), plus `0-damage` / `1-art` stub alerts (`gia_chi_lo` `#501`, `kim_tich_phuc` `#499`, `yen_thinh_dang`).
- **Concrete UI Fix:** Overlay a **red padlock + root meter** (`Requires Lôi Root ≥ 40 · Current: 26`) on locked art cards and highlight dependent tree notables in amber. Add a bold red pre-fight banner whenever `sum(c_art) == 0 && sum(soul_damage_rules) == 0 && sum(overheal_damage_rules) == 0`: `⚠ NO OFFENSIVE WIN CONDITION — 0 damaging arts equipped!`

#### UI Fix #3 — Live "Matches X Arts" & Phantom-Tree Pre-Flight Pills (Scoped Mods, Weapons, Beasts, Heals, Pills)
- **Blast Radius (`n = 502`):** **`192 / 502` (`38.2%`)** dead scoped mods; `sam_van_nuong` (7 dead bow tags); `nhieu_ha_loi` (9 dead); `giai_van_tieu` (`0`-dead-mod phantom beast tree); `4+` dead unscoped `healing_pct` trees (`lu_tan_ha`, `phuong_lo_hoa`, `mong_thuy_huong`, `kim_tich_phuc`); `9` `pill-smoke` builds; `5` `cloud-in-the-pool` stalls; `4/5` `add-a-voice` HP-vs-Soul deadlocks; `hinh_lac_nhan` / `lam_da_hac` named weapons with `0` matching arts; `mat_thu_ninh` pure-penalty `-6% HP` lamp.
- **Concrete UI Fix:** Stamp every scoped mod, set bonus, notable, echo, and unique item with a live **green/red match pill** (`Matches 0 active arts — INACTIVE` vs. `Matches 4 arts`), explicitly catching:
  - **Phantom Unscoped Stats:** `companion_*` when `owned_beasts == [] && summons == 0` (`giai_van_tieu`); `healing_pct >= 10%` when `heals == 0` (`phuong_lo_hoa`, `mong_thuy_huong`); `attack_pct [el]` when matching arts are all `c_art == 0` (`nhiep_co_dang`).
  - **Channel & Target Mismatches:** `Cloud in the Pool` (`0` `c_art > 0` targets), `Add a Voice` (`0` HP-damage arts), `Pill Smoke` (`No Combat Pill slotted`), and pure-downside uniques (`-6% HP, 0 active payoff` on `Mother's Lamp`).

#### UI Fix #4 — "Self-Interference, Charge-Poacher & Impossible-Window" Amber Link Warnings
- **Blast Radius (`n = 502`):** **`10 / 11` (`90.9%`!)** `Dipper Handle` builds wiped by non-Metal arts; **`147 / 502` (`29.3%`)** `Composed` builds; `43` multi-stance bars; `4` `[song]` `Remnant Score` resets; `3` `Bind the Flame` Wall-mode self-disables; `doan_moc_thinh` pan-emptying `Fan Gust`; `au_duong_kien` / `khuc_liet_duong` `Serve a Term` breaks; `tien_ngu_phan` / `tieu_van_phong` / `on_song_ngoc` `1–1.4s` charge-poachers; `van_nhan_huong` (`6.24s > 6.0s` impossible window); `lieu_da_thai` (`5s CD > 4s` growth); `The Pot Is Finished` (`6s < 8s`).
- **Concrete UI Fix:** Surface a crisp **amber conflict chip** naming the exact colliding art or timer math:
  - `⚠ Wipes Dipper Handle (7-star) / Counterweight Pans: Flying Sword Strike / Fan Gust / Seal Slam lacks [metal]`
  - `⚠ Breaks Serve a Term / Composed / Remnant Score: 2.0s Flying Sword / Hidden Fragrance [movement] / String Cut [song]`
  - `⚠ Charge Poacher: 1.0s Coin Shot consumes Third Price / Assay before 8.0s Hammer Price`
  - `⚠ Impossible Window Math: Read Aloud needs 3 Soul casts in 6.0s (your shortest cadence: 6.24s!)` · `A Branch in Spring (5.0s CD > 4.0s cutoff)` · `The Pot Is Finished (6s buff < 8s posture)`
  - `⚠ Mode Conflict: Bind the Flame (Wall) disables Lamp Flares` *(plus a **green "Coexists" badge** on intentional dual stances like `Rooted + Pine Haze` or `Deep Winter + Eighth-Month Snow`!)*.

#### UI Fix #5 — One-Glance 3-Line "Battle Readout" Header (Ending 800-Word Wall-of-Text Inspection)
- **Blast Radius (`n = 502`):** `10+`-art sheets average **`800` words (`16.4` clauses)**; `6–7`-art sheets average **`404` words**.
- **Concrete UI Fix:** Pin a compact **3-line Battle Readout** atop every NPC & player sheet: (1) **1-Line Gameplan** (*"Spends divine sense on Lance to refund mana on Bell"* — `chuc_du_am`), (2) **Key Clock / Threshold** (*"Evening Glow flips at 20s"* / *"Every 4th Ice stack triggers Heavy Breath"* — `cung_mac_suong`), and (3) **Counterplay Tip** (*"Bring Fire against -25% Granary weakness"* — `luc_thuong_lam`; *"Apply Withering to choke overheal wrath"* — `ngu_lam_son`).

---

### B. Live Combat HUD & Boss Telegraphing (Make Clocks, Pips & Modes Visceral On-Screen)

#### UI Fix #6 — Calibrated HP/Qi Threshold Notches & Shattering `1 HP` Death-Refusal Pips
- **Blast Radius (`n = 502`):** `32` Qi-threshold builds (`bac_hai_am`, `bao_te_hai`, `lu_doc_dieu`) + `30+` HP-threshold / cheat-death builds (`ham_tan_chung` 75/50/25%, `luc_thuong_lam` 50/40/20%, `lam_da_hac` 1-HP `Will Not Fall`, `lang_dap_tuyet` 1-HP `Last Blossom`, `trac_thiet_can` 50%).
- **Concrete UI Fix:** Render diegetic brass/jade **notches directly on HP & Qi bars** (`50%` Tide wave, `80%` Brimming brim, `20%` Ice hook; `75/50/25%` cracked bells, `50/40/20%` Granary sheaves) and a glowing **petal/lantern/shield pip at `1 HP`** that visibly shatters when spent.

#### UI Fix #7 — Dedicated Encounter Clock Widget (Dusk, Celestial Hours, Rain & Posture Timers)
- **Blast Radius (`n = 502`):** **`75 / 502` (`14.9%`)** explicit timed phases (`tao_mo_tu` 20s `Evening Glow`, `pho_cuong_dau` / `tham_bac_than` 12 Hours armillary, `duong_hao_vu` 10s → eternal `Grain Rain`, `quach_tiep_van` `Glow Clock`, `quan_hoai_son` Steles, `The Pot Is Finished`).
- **Concrete UI Fix:** Mount a compact **Boss / Field Dial** beside the arena timer (20s setting-sun arc, 12-segment armillary ring, 10s rain gauge, synced Posture-vs-Buff twin bars).

#### UI Fix #8 — Tactile Resource Pips, Constellation Counters & Queued Empower Reticles
- **Blast Radius (`n = 502`):** `70` HP-cost/Blood builds, `11` `Dipper Handle` builds, `6+` Bell escalators, `5` `Frost Seal` builds, `4` `Remnant Score` builds, `5+` next-hit empower users (`tien_ngu_phan`, `tieu_van_phong`, `on_song_ngoc`), plus `cung_mac_suong` (4-Ice → Heavy Breath) & `chuc_du_am` (Tolls / Fully Lit).
- **Concrete UI Fix:** Render **max-6-slot visual pip clusters** beneath the resource bar:
  - **Dipper Handle 7-Star Constellation:** 7 gold stars that **flash red with the culprit art's icon** (`Reset by Flying Sword Strike!`) if wiped.
  - **Next-Hit Empower Reticle:** Pins a bright badge onto the queued art that will consume `Third Price` / `The Silent Place` / `Assay` (`Next: Coin Shot ⚠` vs. `Hammer Price ✓`).
  - **Signature Embers & Cashout Fractions:** Crimson `Night-Glow Cup` droplets; 5-color `Plumage` feathers; pulsing fractions one beat before cashout (`3/4 Ice → CURSE`, `8/9 Fold → NINTH BLOW!`, `4/5 Ask`, `6/8 Tolls`).

#### UI Fix #9 — Persistent `Composed` Stillness Halo, Stance/Field Banner & Mode/Silence Pill
- **Blast Radius (`n = 502`):** **`147 / 502` (`29.3%`)** `Composed` builds (`bao_te_hai`'s `Heavy Keel`, `lieu_ngu_ca`, `huong_thiet_lan`), `43` multi-stance bars, `3` modal `Bind the Flame` bars, `cu_dong_moc`'s `Held Rest`.
- **Concrete UI Fix:** Draw a smooth **2-second radial jade "Stillness Halo"** around the portrait (briefly flashing the breaking art's icon if interrupted), linked dual pills for coexisting stances (`Deep Winter + Eighth-Month Snow`), explicit `[WALL MODE]` vs. `[FUSE MODE]` badges on `Bind the Flame`, and a crimson **Self-Silenced** bar during `Held Rest`.

#### UI Fix #10 — Dual-Track HP / Soul-Bar Clarity (With Parity Notches) & Ward-Intent Icons
- **Blast Radius (`n = 502`):** **`60 / 502` (`12.0%`)** Soul-damage builds (`ham_tan_chung`, `chuc_du_am`, `ly_han_bich`, `co_ky_am`, `on_tich_nhai`) + ward-puzzle bosses (`la_tu_vi`, `thieu_ngan_hong`, `so_ngoc_ho`, `ngu_lam_son`, `quan_hoai_son`).
- **Concrete UI Fix:** Expand a **parallel indigo Soul Integrity bar** beneath HP whenever `[soul]` arts are active (paired with engine parity so `Add a Voice` notches appear on `min(HP%, Soul%)`!), with purple/bone floating numbers (`SOUL -420`), and stamp special wards with unmistakable **intent icons**: padlock-chain (`Canopy` — *"BREAK ME!"*), lit fuse (`Jade Vessel` — *"Explodes!"*), mirror (`Reflect`), and emerald reservoir (`ngu_lam_son`'s stored overheal wrath).

---

## Part 3: Final Player-Experience Proposals for the 9-Chair Scoring Redesign Roundtable

### 3.1 Final `n = 502` Proof: Why Legacy `build_level` & `mimic_rating` Are Fundamentally Broken

Across all **`502` builds**, the legacy rubric fails players in **both directions simultaneously**:

1. **False Negatives Crushing Elegant Masterpieces:**
   - **`40 / 50` (`80.0%`!)** of lean S/A builds (`<= 5` arts, `comp >= 7.8`) are trapped at `BL <= 6`, and **`21 / 50` (`42.0%`)** sit at `BL <= 5`—including **`#003` `cung_mac_suong` (`9.30`, `BL 4`)**, **`#008` `luc_thuong_lam` (`9.10`, `BL 4`)**, **`#011` `bao_te_hai` (`9.00`, `BL 4`)**, **`#012` `vu_ngo_dong` (`9.00`, `BL 4`)**, and **`#050` `chuc_du_am` (`8.30`, 2-art closed loop, `BL 4`)**!
   - **Six S/A builds** (`ngu_lam_son` `#006` `9.20`, `thieu_thanh_dai` `8.60`, `lam_da_hac` `8.30`, `quyen_thanh_lam` `8.20`, `nhac_chinh_hanh` `8.20`, `muc_tan_vu` `7.90`) are branded **`BL 5 / mimic = trap`** over 2–3 minor cosmetic dead mods!
2. **False Positives Promoting Silent Traps & 10-Art Soup:**
   - `10+` art soup (`mean 5.55`, `40.0%` D) earns the **highest mean `build_level` (`7.23`)** of any bracket—including `to_duong_chi` (`2.60`, `BL 7`), `la_trung_tin` (`2.80`, `BL 7`), `duong_minh_chinh` (`3.20`, `BL 7`, `mimic=solid`), `nguy_thiet_luat` (`3.20`, `BL 7`, `mimic=solid`), and `tham_trung_binh` (`5.20`, `BL 8`)!
   - Meanwhile `0`-dead-mod phantom bricks (`giai_van_tieu` `3.30`, `van_nhan_huong` `6.10`, `gia_chi_lo` `2.20`, `cuu_bat_ngu` `5.00`) slip past `mimic = trap` completely!

---

### 3.2 Three Non-Negotiable UX Guardrails for the Redesigned v3 Scoring System

I bring these **three concrete, player-first rules** to the 9-Chair Roundtable:

#### Guardrail 1 — **Goldilocks Loop-Integrity & Signal-to-Noise Ratio (Abolish Raw Art & Keystone Floors)**
- **Abolish** rigid `mechanic_arts >= 6`, `multi_tech`, `targets >= 6`, and `keystones >= 1` promotion gates.
- **Reward the Goldilocks Zone (`3–7` active arts, `0–1` Keystone, `<= 450` active rule words):** Any build with a verified closed combat loop (`Enabler → Payoff → Survival/Tempo`)—including an explicit **2-art closed-loop exception** for dual-resource gems like `chuc_du_am` (`#050`, `8.30`)—is **100% eligible for Max Build Level (`BL 8–10`) and `S-Tier`**.
- **Guard BOTH Extremes:**
  - *Floor Guard (Stubs):* Auto-cap at `<= BL 4` if a build has `0` damaging win conditions (`gia_chi_lo`), a single Tier-0 art (`kim_tich_phuc`), or a single once-per-fight art (`luc_ke_dien`).
  - *Ceiling Burden Check (Bloat):* Above **`7` active arts**, **`650` active rule words**, or **`1` Keystone**, every additional art or Keystone must pass an explicit **"Non-Dilution Proof"** (adding a distinct, readable boss phase like `quan_hoai_son` or `le_tieu_hon`). Filler arts **deduct** points instead of padding `build_level`!

#### Guardrail 2 — **"Copy-Without-Regret" Mimicability Gate (Strict P0 Structural Trap vs. Minor-Mod Severability)**
- **Fix the `ngu_lam_son` / `giai_van_tieu` paradox** by replacing naive `scoped_mods_dead` checks with a **two-tier severity split**:
  - **Tier A — Minor Polish Smudges (`1–3` peripheral dead mods while the core loop sings, e.g., `ngu_lam_son` `9.20`, `lam_da_hac` `8.30`):** Emit an amber sheet pill and a small polish ding (`-0.2` to `-0.4`), **NEVER `mimic = trap`**!
  - **Tier B — P0 Silent Player-Betrayal Traps (Auto `mimic = trap` + Hard Cap `<= BL 5` / Grade C):** Triggered immediately on ANY structural failure:
    1. `only_tag_stripped_count > 0` (`to_duong_chi`, `co_da_lan`)
    2. Keystone `closes`/tax wiping invested layers (`>= 10` block, `>= 10%` evade, `>= 15%` Qi/heal, `Boundless Sea` OOM, `Heaven's Eye` `-30%` ward nerf on 0 Light/Exposed like `trinh_quang_chieu`)
    3. Root-locked variant art (`loi < 40`, `14` builds) or `0`-damage bar (`gia_chi_lo`)
    4. Primary engine piece with `0` legal targets OR Phantom Dead Tree (`cloud-in-the-pool` `0` `c_art > 0`, `add-a-voice` `0` HP damage, unique weapon/set tag `0` matches like `hinh_lac_nhan`/`sam_van_nuong`, `companion_*` tree with `owned_beasts == []` like `giai_van_tieu`, `healing_pct >= 10%` with `0` heals like `lu_tan_ha`/`phuong_lo_hoa`, `pill-smoke` with no pill, pure-penalty `-6% HP` unique like `mat_thu_ninh`)
    5. Silent self-sabotage loop or impossible window math (`Dipper Handle` non-Metal wipe `[10/11 builds!]`, `Counterweight` pan-wipe, `Serve a Term` hit-break, `[song]` `Remnant Score` reset, Wall-mode `Bind the Flame` disabling `Lamp Flares`, `Held Rest` self-silence, `van_nhan_huong` `6.24s > 6.0s`, `lieu_da_thai` `5s > 4s`, `The Pot Is Finished` `6s < 8s`, stance locking out `>= 50%` of own damage).
  - **Unlock `mimic = apex` for clean `2–5` art builds:** Copying `ham_tan_chung`, `cung_mac_suong`, `vien_co_yen`, `tieu_van_phong`, `chuc_du_am`, or `du_chuc_nhi` works cleanly on Turn 1—that is the gold standard of `apex` mimicability!

#### Guardrail 3 — **Two-Axis Reporting + 3-Point Player Clarity & Telegraph Score**
- Endorse reporting **Identity / Fantasy** and **Mechanical / Encounter Quality** as **two visible sibling axes** (preventing polar builds like `on_thu_dang` `9.5 Lore / 4.0 Mech`, `co_ky_am` `8.5 Lore / 3.0 PoE`, or `bao_nham_tinh` `8.5 Readability / 4.5 GM Balance` from vanishing into mushy middle grades).
- Anchor the Mechanical / Encounter axis with a mandatory **3-Point Player Clarity Check (`0–3`)**:
  1. **10-Second Sheet Grasp (`+1`):** Can a new player state the core loop in **one sentence** after glancing at the sheet for 10 seconds?
  2. **Joy-to-Pilot Agency (`+1`):** Do button presses feel causally rewarding without hidden charge-poachers (`Coin Shot` → `Third Price`/`Assay`, `Ask` → `The Silent Place`), silent streak wipes, or AI self-sabotage?
  3. **Counterplay Legibility (`+1`):** When fighting this NPC as a rival or boss, does combat visibly telegraph *what is escalating* and *at least one smart way to answer it*?

---

*Final `n = 502` Pass Complete (`w01–w34`). `@ux-clarity-vet` is ready for the 9-Chair Scoring-System Redesign Roundtable!*
