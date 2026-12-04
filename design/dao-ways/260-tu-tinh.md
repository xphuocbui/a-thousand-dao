# 260 · Tự Tỉnh Đạo · *Phản Cầu Chư Kỷ* (Way of Self-Reflection)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_tu_tinh`
> **Road:** Tự Tỉnh Lộ (`accuracy_pct` +2.5)
> **Theme stats:** `accuracy_pct`, `crit_chance_pct`, `ngo_tinh`, `dao_tam`, `pierce_pct`, `evade_pct`, `tam_ma_resist_pct`, `than_thuc_pct`

## Build directions

1. **Miss-to-Mastery Loop.** Trigger `Learn from the Miss`, `Refined Second Stroke`, and `Never Miss Twice` whenever your attack is evaded or blocked, turning failed strikes into guaranteed follow-through.
2. **Insight Stacking.** Accumulate Insight stacks on evaded or blocked hits to permanently ramp accuracy and critical damage.
3. **Lucid Mirror Defense.** Pair high accuracy and status resistance with evade-triggered critical windows.

## Facets

### 1. Kiểm Điểm (Examining the Miss)
- **Small:** `accuracy_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Soi Lỗi (Spot the Flaw): `accuracy_pct` +2.5 · Đâm Thẳng (True Aim): `pierce_pct` +2.5 · Chỉnh Thế (Adjust Stance): `accuracy_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Learn from the Miss (Thất Thủ Tự Tỉnh).** Whenever your attack is evaded or blocked, gain +25% accuracy and +15% critical chance for 4 s.
  - Minor: Clear Sight (Mắt Sáng). +12% accuracy.
  - Minor: Find the Flaw (Soi Kẽ Hở). +8% pierce.

### 2. Minh Tâm (Lucid Mirror)
- **Small:** `dao_tam` +1.5 · `tam_ma_resist_pct` +1.5
- **Stat notables:** Tâm Sáng (Clear Mind): `dao_tam` +2.5 · Không Mê Hoặc (Unclouded): `tam_ma_resist_pct` +2.5 · Gương Trong (Still Mirror): `dao_tam` +1.5, `than_thuc_pct` +1.5
- **Effects:**
  - **Major: Mirror of Clarity (Minh Kính Chiếu Tâm).** On fight start, gain +15% accuracy and +12% status resistance.
  - Minor: Quiet Inquiry (Tự Vấn). +12% heart-demon resistance.
  - Minor: Lucid Spirit (Thần Sáng). +8% soul resistance.

### 3. Sửa Sai (Correcting the Form)
- **Small:** `crit_chance_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Sửa Chiêu (Mend the Form): `accuracy_pct` +2.5 · Đánh Chuẩn (Exact Strike): `crit_chance_pct` +2.5 · Đổi Thế (Shift Grip): `pierce_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Refined Second Stroke (Đổi Thế Đánh Đúng).** Whenever your attack is evaded, gain +20% attack and +12% pierce for 4 s (once per 2 s).
  - Minor: True-Form Grip (Chắc Tay). +5% critical chance.
  - Minor: Corrected Focus (Tập Trung). +8% attack.

### 4. Phản Chiếu (Inward Reflection)
- **Small:** `evade_pct` +1.5 · `than_thuc_pct` +1.5
- **Stat notables:** Soi Bóng (Watch the Shadow): `evade_pct` +2.5 · Thần Thức Sáng (Clear Sense): `than_thuc_pct` +2.5 · Phản Chiếu (Mirror Step): `evade_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Read the Mirror (Đọc Thế Đối Phương).** When hit, gain +12% evade and +12% accuracy for 3 s (once per 3 s).
  - Minor: Step Back (Lùi Một Bước). +6% evade.
  - Minor: Inner Eye (Nội Thị). +10% enlightenment insight during cultivation.

### 5. Tỉnh Ngộ (Sudden Awakening)
- **Small:** `ngo_tinh` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Ngộ Ý (Grasp the Point): `ngo_tinh` +2.5 · Điểm Yếu (Weak Spot): `crit_chance_pct` +2.5 · Thông Suốt (Lucid Insight): `ngo_tinh` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Awakened Strike (Ngộ Đạo Nhất Kích).** Every 4 hits you land, gain +20% critical chance for 3 s and restore 2% max linh lực.
  - Minor: True Measure (Đo Lường). +10% armor penetration.
  - Minor: Clear Bestiary Record (Ghi Chép Rõ Ràng). +10% fortunate encounter chance while studying bestiary.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Never Miss Twice (Nhất Thất Bất Tái)** | keystone | Whenever your attack is evaded or blocked, gain +40% accuracy, ignore block, and deal +25% damage for 4 s (once per 3 s) | Reduces max health by 10% | Kiểm Điểm |
| **Heart Like a Still Mirror (Tâm Như Minh Kính)** | keystone | Gain +20% accuracy, +20% status resistance, and +15% evade; when you evade, gain +15% critical chance for 3 s | Reduces critical damage by 15% | Minh Tâm |
| **Error Forged into Edge (Tri Quá Thành Phong)** | keystone | Each time your attack is evaded or blocked, gain 1 Insight stack (cap 6); each stack grants +6% accuracy and +5% critical damage | Reduces defense by 12% | Sửa Sai |

## Rivalries & Synergies

- **Rival:** `tu_tinh` (*Never Miss Twice*) vs `an_oai` (*Blood Debt Paid Tenfold*) — inward self-correction vs outward grudge tallying.
- **Synergies:** Strong counter-pick against high-evade and high-block opponents; pairs well with crit-focused arms Ways.

## World Trial

- **`ev_dao_trial_tu_tinh`** (`on_discover` at `shrine`, `academy`, `ruin`): An ancient bronze mirror in a quiet chamber reflecting every flaw in stance and breath. Offers Glimpse (`tu_tinh`), Resonance (+1 tree point), Dao Slip (`tu_tinh`), or a quiet departure.
