# 184 · Khai Khí Đạo · *Khí Hải Sinh Sinh* (Way of Primal Breath)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_khai_khi`
> **Road:** Khai Khí Lộ (`linh_luc_pct` +2.5)
> **Theme stats:** `linh_luc_pct`, `linh_luc_regen_pct`, `linh_luc_regen_inc_pct`, `art_cost_pct`, `linh_luc_on_crit_pct`, `art_speed_pct`, `attack_pct`, `cultivation_speed_pct`

## Build directions

1. **Full-Sea Pressure.** Maintain >65%–70% linh lực to keep Tidal Qi Pressure and Boundless Dantian Sea active for sustained art damage.
2. **Breath Return Loop.** Pair Post-Burst Qi Return and Tidal Breath Return to refund spent qi immediately after every art burst.
3. **Overflow Ward Engine.** Push linh lực past maximum to convert excess qi into renewable ward shields and temporary damage surges.

## Facets

### 1. Hải Khí (Sea of Qi)
- **Small:** `linh_luc_pct` +2.0 · `attack_pct` +1.0
- **Stat notables:** Biển Rộng (Vast Reservoir): `linh_luc_pct` +3.0 · Sóng Trào (Tidal Surge): `attack_pct` +2.5 · Khí Sung (Full Vessel): `linh_luc_pct` +2.0, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Tidal Qi Pressure (Khí Hải Áp Đỉnh).** While above 65% linh lực, gain +18% damage and +10% art speed.
  - Minor: Expanded Dantian (Mở Rộng Đạo Nguyên). +12% max linh lực.
  - Minor: Full-Breath Might (Khí Thế Sung Mãn). +8% attack.

### 2. Hô Hấp (Deep Inhalation)
- **Small:** `linh_luc_regen_pct` +2.0 · `linh_luc_regen_inc_pct` +2.0
- **Stat notables:** Hít Sâu (Deep Draw): `linh_luc_regen_pct` +3.0 · Thở Dài (Long Exhale): `linh_luc_regen_inc_pct` +3.0 · Nhịp Thở Đều (Steady Cadence): `linh_luc_regen_pct` +2.0, `linh_luc_pct` +2.0
- **Effects:**
  - **Major: Rhythmic Qi Inhalation (Quy Tức Sinh Khí).** Every 4 s, restore 4% max linh lực and gain +20% linh lực regeneration for 2 s.
  - Minor: Deep Breath (Hơi Thở Sâu). +15% linh lực regeneration.
  - Minor: Breath Cultivation (Điều Tức Tu Luyện). +4% cultivation speed.

### 3. Tức Phục (Breath Return)
- **Small:** `art_cost_pct` +1.5 · `linh_luc_on_crit_pct` +2.0
- **Stat notables:** Tiết Khí (Conserve Breath): `art_cost_pct` +2.5 · Bạo Hồi (Crit Refill): `linh_luc_on_crit_pct` +3.0 · Thu Khí (Reclaim Qi): `art_cost_pct` +1.5, `linh_luc_regen_pct` +2.0
- **Effects:**
  - **Major: Post-Burst Qi Return (Thu Tức Hoàn Nguyên).** Whenever you fire an art, restore 3% max linh lực (once per 2 s).
  - Minor: Trimmed Cost (Giảm Hao Tán). -8% art linh lực cost.
  - Minor: Strike Recovery (Hồi Khí Khi Đánh). +10% linh lực on crit.

### 4. Đan Điền (Dantian Reservoir)
- **Small:** `linh_luc_pct` +2.0 · `linh_luc_regen_inc_pct` +2.0
- **Stat notables:** Khí Tụ Đạo Nguyên (Dantian Core): `linh_luc_pct` +3.0 · Linh Tuyền (Spirit Spring): `linh_luc_regen_inc_pct` +3.0 · Trào Dâng (Wellspring): `linh_luc_pct` +2.5, `linh_luc_regen_pct` +2.0
- **Effects:**
  - **Major: Overflowing Qi Ward (Khí Tràn Hộ Thể).** When your linh lực overflows, gain a 5% max-health ward shield for 4 s (once per 4 s).
  - Minor: Steady Reservoir (Đạo Nguyên Vững Vàng). +10% ward efficiency.
  - Minor: Quiet Gathering (Tụ Linh Tĩnh Thất). +10% seclusion cultivation gain.

### 5. Vạn Tức (Ten-Thousand Breaths)
- **Small:** `art_speed_pct` +1.5 · `linh_luc_regen_pct` +2.0
- **Stat notables:** Liên Tức (Continuous Breath): `art_speed_pct` +2.5 · Dưỡng Khí (Nurtured Breath): `linh_luc_regen_inc_pct` +2.5 · Tuần Hoàn (Endless Cycle): `art_speed_pct` +1.5, `art_cost_pct` +1.5
- **Effects:**
  - **Major: Unbroken Breath Cycle (Vạn Tức Bất Tuyệt).** Every 3 arts fired grant 1 Primal Breath stack (cap 5, +6% linh lực regeneration and +4% damage each).
  - Minor: Effortless Release (Nhẹ Nhàng Xuất Chiêu). +8% art speed.
  - Minor: Clear Breath (Khí Lưu Thông). +10% status resistance while above 50% linh lực.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Boundless Dantian Sea (Khí Hải Vô Biên)** | keystone | Gain +20% max linh lực and +25% damage while above 70% linh lực | Basic attack speed is reduced by 15% | Hải Khí |
| **Tidal Breath Return (Hồi Tức Quy Nguyên)** | keystone | Firing an art refunds 18% of its linh lực cost (once per 2 s) | Health regeneration is reduced by 15% | Tức Phục |
| **Overflowing Qi Crown (Khai Khí Quán Đỉnh)** | keystone | When linh lực overflows, convert the surge into an 8% max-health shield for 5 s and +15% damage for 3 s (once per 4 s) | Evade chance is reduced by 15% | Đan Điền |

## Rivalries & Synergies

- **Rival:** `khai_khi` (*Boundless Dantian Sea*) vs `cuc_canh` (*Overdrive Apex*); `khai_khi` (*Overflowing Qi Crown*) vs `cuc_canh` (*Thin-Line Ascension*).
- **Synergies:** Pairs naturally with high-cost art builds (`than_thong`) and ward-focused defenses.

## World Trial

- **`ev_dao_trial_khai_khi`** (`on_arrive` at `mountain`, `spirit_vein`, `lake`): A rhythmic spirit spring rising and falling like a slow breath. Offers Glimpse (`khai_khi`), Resonance (+1 tree point), Dao Slip (`khai_khi`), or a quiet departure.
