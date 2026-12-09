# Game Master & World-System Balance Critique — *Ten Thousand Daos* (Pilot 50 Audit)

**Reviewer:** `@game-master` (Game Master & World-System Balance Architect)  
**Scope:** Full audit of all 50 Pilot Cast builds (`batch_01` + `batch_02`), Elo simulation diagnostics, gear/set progression curves, Đạo Đồ keystone webs, and realm/sect power hierarchy.

---

## 1. Overall Enjoyment & Impression of the Game / Build System

**Honest Rating: `8.0 / 10`**

*Ten Thousand Daos* already has one of the most genuinely exciting, interlocking buildcraft architectures I have audited in an indie RPG/autobattler. When a build clicks—like **Mạc Quy Khư** (`mac_quy_khu`, 9.5), **Nhiếp Tẫn Sa** (`nhiep_tan_sa`, 9.5), **Đoàn Thanh Lãng** (`doan_thanh_lang`, 9.0), **Thái Lê Tuyết** (`thai_le_tuyet`, 9.0), or **Giả Hồi Xuân** (`gia_hoi_xuan`, 9.0)—the six layers (Stats/Roots → Techniques/Arts → Named Artifacts/Sets → Wards/Reserves → Đạo Đồ Tree/Keystones → The Way) weave together into a boss or ally who *feels* exactly like their place in the world. Mechanics like **Đoạn Thương Hải**'s Thunder-drinking mirror, **Giả Hồi Xuân**'s poison-into-healing clinic set, **Diêm Tử Tô**'s unlit Cold Furnace hoarding heals until 40% HP, and **Sử Hoành Dực**'s split *Twin Wings* set (missing the right fan held by Cố Dạ Lan) turn dry stat blocks into unforgettable sandbox storytelling and counterplay.

**What currently prevents this from being a `9.5 / 10` system is the absence of hard balance guardrails.** Across the 50 builds, the engine's freedom routinely lets extreme outliers slip through in both directions:
- A Kết Đan minor-sect forester (`luc_thanh_sam`, 64.5k Elo, 1.821x median) outscores over two-thirds of the continent's Nguyên Anh elders and almost every Great Sect Master.
- A single G4 sword (`nhat_thuc_thien_quang_kiem` on `tu_nhat_minh`) packs **18 massive stat lines**—3–4x the normal G4 budget—pushing him to 1.504x Nguyên Anh median despite an incoherent 7-keystone grab-bag.
- Meanwhile, flagship Nguyên Anh heroine **Vệ Tinh Hàn** (`ve_tinh_han`) sits dead last in her realm at **2.5% Elo** (42.8k, losing to more than a dozen Kết Đan fighters), and renowned Grand Elders/Duelists (`to_duong_chi`, `co_da_lan`, `thang_vo_ta`) silently delete 33%–67% of their own combat arts via `only_tag` keystones.

The core system is **deep, joyful, and worth investing in**—it simply needs disciplined GM guardrails so world stature, loot progression, and mechanical truth align.

---

## 2. What the Game Should ADD

1. **Automated Artifact Grade Stat-Budget Linter (`G1–G4` Caps)**
   - Enforce explicit mod-count and stat-magnitude budgets per grade (e.g., G1: 1–2 mods, G2: 2–3, G3: 3–4, G4: 4–6 + 1 unique effect).
   - No single G4 weapon should ever carry 18 stat lines (`nhat_thuc_thien_quang_kiem`) while peer G4 relics carry 4–5. If a player can loot, craft, or mimic this sword, it instantly breaks the G4 endgame economy.
2. **Cross-Realm Elo Envelope & Sect-Hierarchy Automated Audit**
   - Add a CI balance check enforcing clean realm bands and political hierarchy sanity:
     - **Realm Ceiling Guard:** Flag any Kết Đan build exceeding `~50k Elo` or `1.40x` realm median (`luc_thanh_sam` at 64.5k / 1.821x; `on_trong_luong` at 52.3k / 1.479x), and any Nguyên Anh build dropping below `~52k Elo` or `0.85x` median (`ve_tinh_han` at 42.8k / 0.744x).
     - **Sect Hierarchy Guard:** Warn when a Great Sect Master sits below `65%` realm Elo (`to_van_chieu` 52.5%, `doan_ngoc_hanh` 55.0%, `manh_da_vu` 57.5%) or when a lower-stage subordinate elder outscores their own Sect Head by `>5,000 Elo` (`nhiep_co_tan` stage-0 at 73.9k vs. stage-2 Head `dam_tung_lai` at 62.4k).
3. **Static Keystone Anti-Synergy & Orphan-Trigger Validator (Pass 2+)**
   - Pass 2 already catches `only_tag` strips and dead scoped mods—extend it to catch **stealth self-sabotage** that currently passes at "100% coherence":
     - `Open Sky` (-30% artifact power, bonus per empty slot) equipped alongside **3 filled item slots** (`tu_nhat_minh`, `tham_trung_binh`).
     - `Keen Edge` (block rating = 0) paired with `+20` or more invested `block_rating` (`do_tinh_ha` wastes **+45 block_rating**; `to_duong_chi` wastes Ironwall Plate's block).
     - `Immovable Mountain` (art speed mods do nothing) paired with significant `art_speed_pct` items/techniques (`quan_hoai_son`, `tram_tich_duong`).
     - `Heaven's Eye` (-30% wards, bonus vs. Exposed) with **0 Exposed applicators** (`tham_chieu_anh`).
     - `Ageless Pine` (Wood buffs never decay) with **0 Wood-buff generators** (`thoi_khinh_hong`, `tu_nhat_minh`).
     - Set/Item effects referencing unslotted arts (`luc_thanh_sam` 3pc referencing `Mountain Cleave`; `ninh_truc_thuc` 3pc referencing Fire arts; `hinh_trong_son` 3pc referencing `Anchor Drop`).
4. **Heroine / Prodigy Heirloom & Growth-Artifact Progression**
   - Give mid/high-realm flagship heroines proper signature relics (`G2` for Trúc Cơ, `G3` 2–3pc for Kết Đan, `G4` 2–3pc for Nguyên Anh), and give Luyện Khí prodigies (`bach_ngung_lo`, `trieu_xich_ha`) low-grade narrative keepsakes (G1/G2) plus scripted Way unlock triggers so their progression feels special from Hour 1 to Endgame.
5. **Decoupled World-Craft / Life-Skill Budget (Separate from Combat Tree Nodes)**
   - Right now, lore-rich alchemists, refiners, and star-diviners (`phan_vat_hoa`, `tham_bac_than`, `diem_tu_to`, `dong_hong_lo`, `ve_tinh_han`) sacrifice 3–6 combat tree nodes or entire keystones (`Sun That Never Sets`, `Spirit Garden`) for `alchemy_success`, `refining_success`, `lifespan_pct`, or `cultivation_speed_pct`, tanking their combat Elo to 32%–48%. Adding a small dedicated **Craft/Lifestyle Mastery** layer—or giving craft notables minor paired combat stats—lets non-martial geniuses keep their world flavor without becoming pushovers.

---

## 3. What the Game Should IMPROVE

1. **Close the Mid/High-Realm Heroine Gear & Power Gap**
   - Early-realm heroines (`bach_ngung_lo` 95.3% LK, `trieu_xich_ha` 91.0% LK, `ta_thanh_loan` 84.3% TC) are tuned well (though `ta_thanh_loan` urgently needs a canonical Way assigned and both `trieu_xich_ha` and `ta_thanh_loan` are missing a 3rd body-gear slot).
   - By contrast, **all five** mid/late-realm heroines (`tham_chieu_anh`, `to_cam_loan`, `ve_tinh_han`, `lang_hong_tieu`, `tieu_lac_anh`) carry **0 named artifacts** and **0 artifact sets**, causing four of them to sit between `2.5%` and `42.9%` realm Elo (and the fifth, `tieu_lac_anh`, to sit at `50%` coherence). Heroines are the player's most frequent allies, rivals, and romance/story anchors—they must not be the worst-geared characters in the cast.
2. **Lift Great Sect Masters & Key Antagonists to Commanding Stature**
   - **Thiên Xu Tông (`doan_ngoc_hanh`, 55.0% NA)** wears a generic base G3 armour and sits behind three of his own elders.
   - **Thính Vũ Lâu (`manh_da_vu`, 57.5% NA)**—the primary demonic rival threatening continental war—sits barely above median (1.003x) while equipping a Lightning drum without a Thunder root.
   - **Lạc Hà Tông (`to_van_chieu`, 52.5% NA)** is held down by 4 dead scoped mods (3 on sleeping `lh-tu-dien`, 1 on her robe) and sits far below her own elder `tram_tich_duong` (80%).
   - **Phất Y Cốc (`thang_vo_ta`, 51.0% KD)** and **Củng Tinh Quán (`tham_bac_than`, 45.0% NA)** underperform their storied reputations.
3. **Eliminate Generic Catalogue Gear on Named Nguyên Anh Pillars**
   - Senior Nguyên Anh figures (`quan_hoai_son`, `khuat_dinh_cuong`, `tham_trung_binh`, `to_duong_chi`) wearing all-G3 or generic catalogue items miss a huge opportunity for memorable boss drops and mimic milestones. Even Tier-B Nguyên Anh elders should carry at least G4 realm-tier equipment or a 2pc sect-office set.
4. **Mass-Audit `[element, buff]` vs. `[element, debuff]` Tag Scoping**
   - One single recurring authoring slip accounts for a massive share of dead scoped mods across the Pilot 50: putting `['tho', 'buff']`, `['moc', 'buff']`, `['thuy', 'buff']`, or `['kim', 'buff']` on items/canons owned by characters who only apply *debuffs* (`tram_tich_duong`, `ve_van_co`, `phan_vat_hoa`, `chau_phi_van`, `to_van_chieu`, `ho_tung_nguyet`, `thoi_khinh_hong`, `nhiep_co_tan`, `uy_thuong_dien`). A quick tag-audit sweep fixes 9 characters in one afternoon.
5. **Ensure Hóa Thần Depth Parity**
   - **Hàn Tử Ngưu** (`han_tu_nguu`, #3 global, 33% Hóa Thần) deserves a 3/3 frontier relic set so he isn't 10.7k Elo behind Mạc Quy Khư, and **Thôi Khinh Hồng** (`thoi_khinh_hong`, #2 global) should expand beyond her surprisingly sparse 6-node Đạo Đồ tree and 1 aux technique.

---

## 4. What the Game Should REWORK

1. **Rework `only_tag` Keystones (`Ten Thousand Swords Return`) & Keystone Stacking Caps**
   - Right now, `Ten Thousand Swords Return` silently strips **8/12 arts** on `to_duong_chi`, **6/11** on `co_da_lan`, and **3/9** on `thang_vo_ta` (including his own sect's signature `brush-the-sleeve`), while only rewarding sword-artifact count (so 1-sword users pay a ruinous tax for +8 L5!).
   - **Rework:** Either (a) replace hard art-stripping with a softer trade-off (e.g., non-sword arts deal 30% less or cannot crit, while pure-sword loadouts gain a bonus), OR (b) enforce strict build-time validation that rejects any NPC/player loadout where `only_tag` strips `>0` arts from their Main Canon.
   - Simultaneously, introduce a **Realm Keystone Cap** (e.g., 1 at Kết Đan, 2–3 at Nguyên Anh, 3–4 at Hóa Thần). Allowing 5–7 keystones (`tu_nhat_minh` 7, `mac_quy_khu` 6, `quan_hoai_son` 5) dilutes keystone identity and piles up contradictory downsides.
2. **Rework Sustain / Stall Scaling & Anti-Fatigue Pacing (Curbing Kết Đan Curve-Breakers)**
   - `luc_thanh_sam` (64.5k Elo, 1.821x Kết Đan median) and `on_trong_luong` (52.3k Elo, 1.479x Kết Đan median) expose an underlying combat-engine math skew: stacked percent-max-HP regeneration + permanent Wood buffs (`Ageless Pine`) + invulnerable/bark stances, or stacked block-rating + percent-max-mana drain (`Twin Bridges`), scale far more steeply across 30–60s auto-fights than offensive burst or control kits—allowing Tier 0/1 Kết Đan kits to out-Elo Nguyên Anh Sect Masters.
   - **Rework:** Apply diminishing returns above high `% health_regen_inc` / stacked `% max-HP/sec` heals, and add a progressive late-fight **Dampening / Overdrive** ramp (e.g., after 35–40s, healing/shielding slowly tapers while damage escalates) so fights stay punchy and Kết Đan sustain walls respect realm boundaries.
3. **Rework Unfinished / Non-Combat Keystones & Empty Canons**
   - `thien_hoa` (Tier 3 Main Canon on `lang_hong_tieu`) unlocks **0 combat arts**—no Tier 1–3 Main Canon should ever be allowed to ship empty.
   - `Thousand Talismans` (`chau_phi_van`) currently applies its `-30% non-talisman damage` downside while its upside is still `pending: talisman stock +2`—never ship an active keystone downside without an active combat upside.
   - Rework stack-consuming set finishers like `do_tinh_ha`'s 3pc *The Called Thrust* so they **snapshot stack-based damage bonuses before consuming the stacks**, eliminating order-of-operations self-cannibalization.
4. **Rework Army/Multi-Companion Scaling for 1v1 Duels**
   - `ngu_tran_bac` (15% Nguyên Anh!) proves that dumping +40% companion stats onto a 1v1 build with a single summon art (`stone-warden-call`) creates a huge stat sink. Companion-commander sets and passives (like *Birds Pay Court to the Phoenix* on `nhiep_tan_sa` and *Drum, Flag and Spear* on `ngu_tran_bac`) need a clean **1v1 fallback clause** (e.g., summoning a temporary vanguard spirit or converting unused companion attack into self/formation power) when fighting solo.

---

## 5. Top 5 Highest-ROI Fixes (Ranked by Player Enjoyment & Balance Health)

1. **Triage the 5 Broken Builds (`lang_hong_tieu`, `to_duong_chi`, `ve_tinh_han`, `co_da_lan`, `tieu_lac_anh`) + `thang_vo_ta`**
   - *Impact:* Instantly eliminates every catastrophic trap (`31%–50%` coherence, `6–8` stripped arts, `2.5%` Nguyên Anh heroine Elo) and rescues flagship heroines & iconic elders from being embarrassing encounters or toxic mimic traps.
2. **Normalize the 3 Extreme Power Outliers (`tu_nhat_minh`, `luc_thanh_sam`, `on_trong_luong`) + Add G4 Budget & Realm-Ceiling Linters**
   - *Impact:* Protects the G4 loot economy from `nhat_thuc_thien_quang_kiem`'s 18-mod inflation, restores the sanctity of the Kết Đan → Nguyên Anh realm wall, and prevents future stat creep automatically.
3. **Ship Signature Named Relics & Sets for Mid/High-Realm Flagship Heroines (`ve_tinh_han`, `to_cam_loan`, `tham_chieu_anh`, `lang_hong_tieu`, `tieu_lac_anh`) + Assign `ta_thanh_loan`'s Beast Way**
   - *Impact:* Massive player-facing delight—the characters players bond with, spar against, and recruit will finally have memorable signature gear and proper realm strength instead of blank shop items.
4. **Run a One-Pass Keystone Anti-Synergy & `[buff]`/`[debuff]` Tag-Scoping Sweep**
   - *Impact:* Fixes 12+ builds in a single surgical data pass (`tham_trung_binh`'s empty-slot `Open Sky`, `do_tinh_ha`'s block-deleting `Keen Edge` & set order, `tram_tich_duong`/`ve_van_co`/`phan_vat_hoa`/`chau_phi_van`/`uy_thuong_dien`'s dead buff/debuff tags), raising panel-wide coherence toward 98%+.
5. **Rebalance Great Sect Masters (`doan_ngoc_hanh`, `manh_da_vu`, `to_van_chieu`, `dam_tung_lai`, `so_ngoc_ho`) Into a True `70%–88%` Nguyên Anh Pillar Tier**
   - *Impact:* Makes challenging a Great Sect Master feel like an authentic xianxia milestone rather than a softer fight than their own hall elders or a minor-sect Kết Đan warden.
