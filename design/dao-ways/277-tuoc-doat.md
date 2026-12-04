# 277 · Tước Đoạt Đạo · *Đoạt Khí Phá Tráo* (Way of Deprivation)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_tuoc_doat`
> **Road:** Tước Đoạt Lộ (`pierce_pct` +2.0)
> **Theme stats:** `pierce_pct`, `resist_pen_pct`, `attack_pct`, `basic_speed_pct`, `accuracy_pct`, `linh_luc_pct`, `crit_chance_pct`, `evade_pct`

## Build directions

1. **Ward & Buff Stripping.** Tear down enemy wards with `sweep_wards`, high ward bypass, and on-hit buff stripping.
2. **Qi Siphon Attrition.** Drain enemy linh lực on every hit while fueling your own pool and amplifying damage against qi-starved foes.
3. **Shatter-and-Plunder.** Trigger free plunder strikes and health steals whenever you break an enemy shield.

## Facets

### 1. Phá Tráo (Strip the Ward)
- **Small:** `pierce_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Xé Bỏ Hộ Tráo (Rend the Ward): `pierce_pct` +2.5 · Bóc Lớp Giáp Khí (Peel the Shell): `resist_pen_pct` +2.5 · Đoạt Tráo (Ward Plunder): `attack_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Ward-Stripping Decree (Tước Tráo Đoạt Thuẫn).** Your hits gain +20% ward bypass and strip 1 buff stack from the foe (once per 2 s).
  - Minor: Pierce the Barrier (Đâm Xuyên Tráo). +10% pierce.
  - Minor: Strip the Guard (Gỡ Lớp Hộ Thân). +10% armor penetration.

### 2. Hút Linh (Drain Qi)
- **Small:** `linh_luc_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Rút Linh Mạch (Tap the Meridian): `linh_luc_pct` +2.5 · Đoạt Khí Hút Nguyên (Siphon Essence): `attack_pct` +2.0 · Tay Nhanh Đoạt Bảo (Swift Seizure): `basic_speed_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Qi-Draining Strike (Thực Khí Đoạt Nguyên).** Your hits burn 2.5% of the foe's max linh lực and grant you 2% of your max linh lực (once per 1.5 s).
  - Minor: Drop-by-Drop Drain (Đoạt Khí Từng Giọt). Gain 4% of damage dealt as linh lực leech.
  - Minor: Captured Qi (Kho Linh Khí). +10% max linh lực.

### 3. Đoạt Thực (Starve Recovery)
- **Small:** `accuracy_pct` +1.5 · `basic_speed_pct` +1.5
- **Stat notables:** Đói Khát Linh Khí (Qi Famine): `accuracy_pct` +2.5 · Cướp Nhanh Hơn (Faster Theft): `basic_speed_pct` +2.5 · Trơ Trọi (Stripped Bare): `pierce_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Starve the Source (Tuyệt Dưỡng Khô Khí).** Your crits apply 1 Leaking Ward stack and 1 Eroded stack for 4 s (once per 1.5 s).
  - Minor: Seize the Edge (Cướp Cơ Hội). +10% accuracy.
  - Minor: Loot Seizure (Đoạt Tài Bảo). +10% loot yield from defeated foes.

### 4. Thừa Cơ (Exploit Stripped)
- **Small:** `crit_chance_pct` +1.5 · `evade_pct` +1.0
- **Stat notables:** Đánh Kẻ Không Giáp (Strike the Unwarded): `crit_chance_pct` +2.0 · Thoát Thân Nhanh (Slip Away): `evade_pct` +2.5 · Nhân Lúc Suy Yếu (Press the Depleted): `attack_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Plundered Advantage (Tước Sạch Lợi Thế).** Each time you strip a buff or break a shield, gain +15% attack and +10% basic speed for 5 s.
  - Minor: Keen Opportunist (Nhạy Bén Sơ Hở). +8% crit chance.
  - Minor: Nimble Step (Bước Chân Trộm Khí). +6% evade.

### 5. Không Tàn (Total Void)
- **Small:** `attack_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Vét Sạch Tàn Dư (Scrape Clean): `attack_pct` +2.5 · Không Chừa Đường Lui (No Reserve Left): `resist_pen_pct` +2.5 · Tước Hết Sinh Khí (Drain Vitality): `crit_chance_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Life-and-Qi Seizure (Đoạt Mệnh Tước Khí).** Your hits leech 6% of damage dealt as health and deal +15% more damage against unshielded foes.
  - Minor: Vital Leech (Cướp Sinh Lực). Gain 5% health leech on hits.
  - Minor: Vein Siphon (Phá Mạch Hút Huyết). +10% attack power.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **All Wards Stripped to Void (Vạn Tráo Giai Không)** | keystone | Your hits sweep wards, strip 1 buff on crit, and gain +30% ward bypass | Your own ward shields have 25% less capacity | Phá Tráo |
| **Devour the Qi Sea (Thôn Phệ Linh Hải)** | keystone | Every hit burns 4% of the foe's max linh lực and restores 3% of your max linh lực; deal +20% damage to foes below 30% linh lực | Your max health is reduced by 12% | Hút Linh |
| **Plunder Heaven and Earth (Tước Đoạt Thiên Địa)** | keystone | When you strip a buff or break the foe's shield, immediately fire a free plunder strike (`c_trig` 0.45) and steal 6% of their max health as healing | Your defense is reduced by 12% | Không Tàn |

## Rivalries & Synergies

- **Rival:** `tuoc_doat` (*All Wards Stripped to Void*) vs `bao_ho` (*Impervious Golden Sanctuary*) — absolute ward stripping vs unbreakable sanctuary shields.
- **Rival:** `tuoc_doat` (*Devour the Qi Sea*) vs `thue_cost` (*Inescapable Heavenly Levy*) — predatory qi theft vs systemic cast taxation.
- **Synergies:** Pairs with high-attack-speed arms to maximize per-hit qi drain and ward sweeping.

## World Trial

- **`ev_dao_trial_tuoc_doat`** (`on_fight_end` at `ruin`, `wilds`, `cave`): An ancient array beneath cracked earth that has drained every nearby relic of its qi. Offers Glimpse (`tuoc_doat`), Resonance (+1 tree point), Dao Slip (`tuoc_doat`), or a cautious departure.
