# 191 · Cân Bằng Đạo · *Thiên Bình Quân Hành* (Way of Dynamic Equilibrium)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_can_bang`
> **Road:** Thiên Bình Lộ (`dao_tam` +2.0)
> **Theme stats:** `dao_tam`, `resist_pct`, `defense_pct`, `attack_pct`, `healing_pct`, `linh_luc_pct`, `khi_huyet_pct`, `status_resist_pct`

## Build directions

1. **Deficit Equalization.** Trigger bonus damage, healing, and qi siphon whenever your health or linh lực share trails the foe's.
2. **Runaway Suppression.** Punish high-health foes and large single hits with Weighed stacks, crit dampening, and buff stripping.
3. **Center-Holding Endurance.** Stack Balance charges every 4 pulses to pair steady damage reduction with rising offensive poise.

## Facets

### 1. Thiên Bình (Heavenly Scales)
- **Small:** `dao_tam` +1.5 · `resist_pct` +1.0
- **Stat notables:** Định Cân (Set the Beam): `dao_tam` +2.5 · Quân Thế (Even Stance): `resist_pct` +2.5 · Bình Hành (Steady Poise): `defense_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Scales of Mutual Measure (Thiên Bình Tương Chiếu).** When your health share is lower than the foe's, gain +15% damage dealt and +12% healing.
  - Minor: Measured Poise (Độ Lượng Quân Bình). +8% defense and +8% resistance.
  - Minor: Balanced Meridian (Tâm Bình Khí Hòa). +10% status resistance.

### 2. Quân Phân (Even Measure)
- **Small:** `attack_pct` +1.5 · `defense_pct` +1.0
- **Stat notables:** Phân Lượng (Weigh the Blow): `attack_pct` +2.5 · Thu Khí (Draw the Breath): `linh_luc_pct` +2.5 · Quân Lực (Balanced Force): `attack_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Balanced Qi Return (Quân Khí Hồi Lưu).** When you fire an art while below 50% linh lực, restore 6% max linh lực (once per 3 s).
  - Minor: Threshold Weight (Ngưỡng Cân). +10% attack while above 50% health.
  - Minor: Regulated Breath (Điều Tức). +10% linh lực regeneration.

### 3. Bù Thiếu (Mending the Deficit)
- **Small:** `healing_pct` +1.5 · `khi_huyet_pct` +1.0
- **Stat notables:** Bổ Hư (Fill the Hollow): `healing_pct` +2.5 · Dưỡng Mạch (Mend the Pulse): `khi_huyet_pct` +2.5 · Tế Khuy (Aid the Deficit): `healing_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Fill the Low Valley (Tổn Cao Bổ Hạ).** When you are hit below 45% health, heal 6% max health and gain a 6% max health ward (once per 5 s).
  - Minor: Gentle Recovery (Hồi Nguyên Chậm). +12% healing power.
  - Minor: Balanced Cultivation (Dưỡng Thần Tĩnh Khí). During seclusion, steady qi circulation grants +12% cultivation speed.

### 4. Ức Dư (Curbing Excess)
- **Small:** `resist_pct` +1.5 · `status_resist_pct` +1.0
- **Stat notables:** Triết Dư (Trim the Excess): `resist_pct` +2.5 · Án Cường (Check the Strong): `status_resist_pct` +2.5 · Hành Luật (Enforce Measure): `dao_tam` +2.0, `defense_pct` +1.0
- **Effects:**
  - **Major: Curb the Runaway (Ức Cường Phù Nhược).** Hits against foes above 70% health deal +14% damage and apply 1 Weighed stack for 4 s (once per 2 s).
  - Minor: Curb Momentum (Hạn Thế). When hit by a crit, reduce incoming crit damage by 18%.
  - Minor: Anchor the Mind (Định Tĩnh). +8% ward efficiency.

### 5. Tuân Độ (Law of Proportion)
- **Small:** `linh_luc_pct` +1.5 · `dao_tam` +1.0
- **Stat notables:** Chuẩn Mực (True Standard): `dao_tam` +2.5 · Thủ Trung (Hold the Center): `defense_pct` +2.5 · Khế Hợp (Harmonized Measure): `linh_luc_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Hold the Center (Thủ Trung Bất Dịch).** Every 4 pulses, gain 1 Balance stack (cap 5); each stack grants +3% damage reduction and +3% damage dealt.
  - Minor: Golden Mean (Trung Dung). +6% max health and +6% max linh lực.
  - Minor: Even Appraisal (Thẩm Định). In market trades and negotiations, gain +10% mission income.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Absolute Scales (Tuyệt Đối Thiên Bình)** | keystone | When you take a hit exceeding 18% of your max health, dampen the excess by 40% and restore 4% max health (once per 4 s) | Your own crits deal 20% less bonus crit damage | Thiên Bình |
| **Borrow Peak to Fill Valley (Tổn Hữu Dư Bổ Bất Túc)** | keystone | When your health is below 50%, siphon 4% of the foe's current linh lực and heal 5% max health every 3 pulses (once per 3 s) | Your healing is reduced by 20% while above 75% health | Bù Thiếu |
| **Law of Mutual Restraint (Tương Chế Chi Pháp)** | keystone | When a foe gains a buff, strip 1 buff stack and grant yourself +10% resistance for 4 s (once per 4 s) | You cannot gain haste above +25% basic speed | Ức Dư |

## Rivalries & Synergies

- **Rival:** `can_bang` (*Absolute Scales*) vs `cuong_vong` (*Crown of Sacred Madness*) — measured equilibrium against unchecked berserk crits.
- **Synergies:** Pairs naturally with sustain, ward, and anti-burst builds that outlast spike-damage opponents.

## World Trial

- **`ev_dao_trial_can_bang`** (`on_discover` at `ruin`, `market`, `sect`): An ancient bronze balance scale swaying between a brimming spirit stone and an empty cup. Offers Glimpse (`can_bang`), Resonance (+1 tree point), Dao Slip (`can_bang`), or a quiet departure.
