# 255 · Nhân Tình Đạo · *Hồng Trần Tụ Ấm* (Way of Mortal Warmth)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_nhan_tinh`
> **Road:** Hồng Trần Lộ (`khi_van` +2.0)
> **Theme stats:** `khi_van`, `dao_tam`, `co_duyen_pct`, `healing_pct`, `healing_taken_pct`, `tam_ma_resist_pct`, `status_resist_pct`, `defense_pct`

## Build directions

1. **Hearth Composure.** Stack status resistance, timer resistance, and heart-demon resistance to remain unshaken through long duels and world trials.
2. **Mortal Sustenance.** Pair pulse-based health and linh lực restoration with shields triggered at low health or on fight start.
3. **Shielded Sanctuary.** Combine `Ever-Lit Hearth` and `Lantern in the Storm` to turn active shields into broad resistance and evasion.

## Facets

### 1. Hương Khói (Hearth & Incense)
- **Small:** `khi_van` +1.5 · `dao_tam` +1.5
- **Stat notables:** Lửa Bếp Ấm (Warm Hearth): `khi_van` +2.5 · Định Tâm Hương (Steady Incense): `dao_tam` +2.5 · Khói Nhà (Home Smoke): `khi_van` +1.5, `tam_ma_resist_pct` +1.5
- **Effects:**
  - **Major: Hearth-Fire Composure (Lửa Bếp An Tâm).** On fight start, gain +12% status resistance and +10% healing taken for 8 s.
  - Minor: Warm Lantern (Đèn Ấm). +8% healing taken.
  - Minor: Ancestral Incense (Khói Hương). +10% heart-demon resistance.

### 2. Duyên Khởi (Mortal Ties)
- **Small:** `co_duyen_pct` +1.5 · `khi_van` +1.5
- **Stat notables:** Gặp Gỡ (Chance Meeting): `co_duyen_pct` +2.5 · Phúc Duyên (Fortunate Bond): `khi_van` +2.5 · Tri Kỷ (Kindred Bond): `co_duyen_pct` +1.5, `dao_tam` +1.5
- **Effects:**
  - **Major: Thread of Mortal Ties (Tơ Duyên Nhân Thế).** Every 5 s, restore 2% max health and 2% max linh lực.
  - Minor: Kindred Spirit (Tri Âm). +12% fortunate encounter chance in mortal ties.
  - Minor: Shared Bread (Sẻ Cơm). +8% healing.

### 3. An Tĩnh (Quiet Composure)
- **Small:** `dao_tam` +1.5 · `tam_ma_resist_pct` +1.5
- **Stat notables:** Lòng Bình (Level Heart): `dao_tam` +2.5 · Trừ Tâm Ma (Clear the Shadows): `tam_ma_resist_pct` +2.5 · Tâm Hòa (Calm Spirit): `status_resist_pct` +1.5, `dao_tam` +1.5
- **Effects:**
  - **Major: Unshaken Mortal Heart (Tâm Bình Khí Hòa).** When hit while below 50% health, gain a 5% max-health shield for 4 s (once per 6 s).
  - Minor: Hearthside Pulse (Mạch Tĩnh). +10% timer resistance.
  - Minor: Clear Conscience (Lòng Ngay). +8% soul resistance.

### 4. Hộ Niệm (Protective Care)
- **Small:** `healing_pct` +1.5 · `healing_taken_pct` +1.5
- **Stat notables:** Thuốc Ấm (Warm Decoction): `healing_pct` +2.5 · Thụ Dưỡng (Grateful Recovery): `healing_taken_pct` +2.5 · Chăm Sóc (Gentle Care): `healing_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Gentle Restoration (Dưỡng Sinh Hồi Khí).** Whenever you heal, gain +8% damage dampening for 3 s (once per 4 s).
  - Minor: Tender Balm (Thuốc Lành). +10% healing.
  - Minor: Warm Guard (Ấm Thân). +8% all resistances.

### 5. Tụ Tình Tâm (Gathered Warmth)
- **Small:** `status_resist_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Che Chở (Shelter): `defense_pct` +2.5 · Vững Tâm (Firm Footing): `status_resist_pct` +2.5 · Ấm Áp (Hearth Glow): `defense_pct` +1.5, `healing_taken_pct` +1.5
- **Effects:**
  - **Major: Lantern in the Storm (Đèn Trong Bão).** While shielded, gain +12% all resistances and +10% evade.
  - Minor: Humble Grit (Bền Bỉ). +10% damage dampening.
  - Minor: Mortal Fortune (Phúc Duyên Thế Tục). +10% mission income.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ever-Lit Hearth (Bếp Lửa Bất Tắt)** | keystone | On fight start and every 8 s, gain a 7% max-health shield for 5 s and heal 2.5% max health | Reduces critical damage by 15% | Hương Khói |
| **Mortal Ties Unbroken (Nhân Duyên Bất Đoạn)** | keystone | Once per fight, refuse down with 12% max health and gain +20% damage dampening for 4 s | Reduces attack by 10% | Duyên Khởi |
| **Calm of Ten Thousand Homes (Vạn Gia An Thái)** | keystone | Gain +18% status resistance, +15% timer resistance, and +15% healing taken while above 40% linh lực | Reduces basic speed by 10% | An Tĩnh |

## Rivalries & Synergies

- **Rival:** `nhan_tinh` (*Mortal Ties Unbroken*) vs `truong_sinh` (*Second Spring of Life*) — mortal warmth clinging to shared ties vs solitary evergreen longevity.
- **Synergies:** Pairs naturally with shield-sustaining or healing-focused Ways that reward staying calm above 40% linh lực.

## World Trial

- **`ev_dao_trial_nhan_tinh`** (`on_arrive` at `market`, `village`, `inn`): A warm hearth lantern in a rainy market night where an elderly innkeeper serves hot porridge to passing travelers. Offers Glimpse (`nhan_tinh`), Resonance (+1 tree point), Dao Slip (`nhan_tinh`), or a quiet departure.
