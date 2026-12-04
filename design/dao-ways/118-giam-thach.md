# 118 · Giám Thạch Đạo · *Điểm Thạch Thành Kim* (Way of Ore-Appraisal)

> **Category:** `craft` · **Gating:** `elements.tho >= 30` · **Silhouette:** `sil_giam_thach`
> **Road:** Giám Bảo Lộ (`pierce_pct` +2.0)
> **Theme stats:** `pierce_pct`, `resist_pen_pct`, `crit_chance_pct`, `crit_damage_pct`, `accuracy_pct`, `refine_grade_chance`, `refining_success`, `attack_pct`

## Build directions

1. **Seam-Reading Precision.** Guarantee critical hits every 4th strike and expose structural weaknesses in armored foes.
2. **Sundered Armor Cleave.** Stack Sundered, Exposed, armor penetration, and ward bypass to shatter tanky defenses.
3. **Refined Grade Sharpness.** Pair weapon-refining grade bonuses with lethal crit damage multipliers.

## Facets

### 1. Quan Mạch (Read the Vein)
- **Small:** `accuracy_pct` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Soi Đá (Inspect the Stone): `accuracy_pct` +2.5 · Tìm Điểm Yếu (Spot the Flaw): `crit_chance_pct` +2.0 · Mắt Tinh (Appraiser Eye): `accuracy_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Seam-Reading Gaze (Nhãn Lực Phân Thạch).** Your hits gain +12% accuracy and +8% crit chance; every 5th hit applies Exposed for 3 s.
  - Minor: Trace the Crack (Đoán Vết Nứt). +10% accuracy.
  - Minor: Keen Appraisal (Ánh Mắt Sắc). +6% crit chance.

### 2. Phân Thạch (Split the Seam)
- **Small:** `pierce_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Tách Đá (Split the Vein): `pierce_pct` +2.5 · Xuyên Khoáng (Piercing Chisel): `resist_pen_pct` +2.5 · Mở Kẽ (Open the Seam): `pierce_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Ore-Splitting Chisel (Khai Khoáng Phá Giáp).** Your crits apply 1 Sundered stack for 4 s (once per 1.5 s) and gain +14% armor penetration.
  - Minor: Sharp Chisel (Mũi Đục Sắc). +10% pierce.
  - Minor: Cut the Stratum (Xuyên Tầng Đá). +10% resistance penetration.

### 3. Trảm Ngọc (Cleave the Jade)
- **Small:** `crit_damage_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Cắt Ngọc (Jade Cut): `crit_damage_pct` +2.5 · Nhát Chém Chuẩn (Clean Cleave): `attack_pct` +2.5 · Phá Thạch (Stone Breaker): `crit_damage_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Jade-Cleaving Strike (Trảm Ngọc Đoạn Thạch).** Your crits deal +22% crit damage and gain +12% ward bypass.
  - Minor: Honed Edge (Lưỡi Cắt Sắc). +15% crit damage.
  - Minor: Stonecutter Blow (Đòn Nặng). +8% attack.

### 4. Tinh Luyện (Grade Refinement)
- **Small:** `refine_grade_chance` +1.5 · `refining_success` +1.5
- **Stat notables:** Chọn Phôi Tốt (Pick Pure Ore): `refine_grade_chance` +2.5 · Giữ Tinh Hoa (Preserve Essence): `refining_success` +2.5 · Rèn Tinh (Fine Temper): `refine_grade_chance` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Pure-Ore Temper (Tinh Khoáng Tẩy Tạp).** Gain +10% attack and +10% armor penetration; your hits against Sundered foes deal +12% more damage.
  - Minor: Raw Jade Eye (Ngọc Thô). +12% refining grade chance.
  - Minor: Sure Refine (Khéo Lò). +10% refining success rate.

### 5. Điểm Kim (Touch of Gold)
- **Small:** `crit_chance_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Chạm Vàng (Golden Touch): `crit_chance_pct` +2.0 · Phá Mạch (Break the Seam): `pierce_pct` +2.5 · Chuẩn Xác (Exact Strike): `accuracy_pct` +1.5, `crit_damage_pct` +1.5
- **Effects:**
  - **Major: Stone-Tapping Shatter (Điểm Thạch Phá Hộ).** Your hits gain +20% ward bypass against shielded foes and +8% crit chance.
  - Minor: Probe the Seam (Thử Đá). +8% pierce.
  - Minor: Gold Vein (Mạch Vàng). +10% refining material yield.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Single Glance Pierces Stone (Nhất Nhãn Thấu Thạch)** | keystone | Every 4th hit you land is a guaranteed crit | Your max health is reduced by 10% | Quan Mạch |
| **Sunder the Fault Line (Phá Thạch Đoạn Mạch)** | keystone | Your crits apply 1 Sundered stack and Exposed for 4 s (once per 2 s) and gain +25% armor penetration | Your defense is reduced by 12% | Phân Thạch |
| **Turn Stone to Gold (Điểm Thạch Thành Kim)** | keystone | Deal +40% crit damage and +18% pierce against Sundered or Exposed targets | Your evade is reduced by 15% | Trảm Ngọc |

## Rivalries & Synergies

- **Rival:** `y_med` (*Immune to Ten Thousand Poisons*) vs `giam_thach` (*Sunder the Fault Line*) — restorative immunity against surgical structural fracture.
- **Synergies:** Pairs naturally with crit-heavy arms builds and armor-shredding strategies.

## World Trial

- **`ev_dao_trial_giam_thach`** (`on_fight_end` at `cave`, `mountain`, `forge`): A rough cliffside boulder sheared open to reveal faint cleavage lines hiding a razor-sharp jade core. Offers Glimpse (`giam_thach`), Resonance (+1 tree point), Dao Slip (`giam_thach`), or a quiet departure.
