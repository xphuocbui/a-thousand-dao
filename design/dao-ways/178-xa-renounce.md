# 178 · Xả Đạo · *Đại Xả Quy Chân* (Way of Great Renunciation)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_xa_renounce`
> **Road:** Xả Ly Lộ (`attack_pct` +2.0)
> **Theme stats:** `attack_pct`, `crit_damage_pct`, `ward_efficiency_pct`, `body_shield_pct`, `art_speed_pct`, `pierce_pct`, `dao_tam`, `tam_ma_resist_pct`

## Build directions

1. **Ward-Release Burst.** Generate periodic ward shields and immediately detonate them on art cast for heavy shockwaves.
2. **Shatter & Cleanse.** Turn shield breaks and debuff cleanses into +30% critical damage, +15% pierce, and instant healing.
3. **Empty-Handed Speed.** Fight unencumbered with 0 ward shield to gain massive art speed and damage amplification.

## Facets

### 1. Xả Tráo (Shatter the Ward)
- **Small:** `ward_efficiency_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Phá Tráo (Break the Shell): `attack_pct` +2.5 · Tích Rồi Xả (Fill to Release): `ward_efficiency_pct` +2.5 · Bạo Kích Ly Thân (Shatter Edge): `crit_damage_pct` +2.5
- **Effects:**
  - **Major: Release the Ward (Xả Tráo Phóng Kình).** When you fire an art while shielded, consume your ward shield to deal a bonus shockwave hit (c_trig 0.55, once per 3 s).
  - Minor: Sharp Shell (Vỏ Mỏng Sắc Bén). +10% ward efficiency.
  - Minor: Stored Force (Lực Tích Tụ). +12% critical damage.

### 2. Buông Bỏ (Shed Attachment)
- **Small:** `dao_tam` +1.5 · `tam_ma_resist_pct` +1.5
- **Stat notables:** Vô Chấp (No Clinging): `dao_tam` +2.5 · Ly Ma (Free of Demons): `tam_ma_resist_pct` +2.5 · Nhẹ Gánh (Unburdened): `art_speed_pct` +2.0
- **Effects:**
  - **Major: Shed to Cleanse (Xả Chấp Thanh Tâm).** When your shield breaks, immediately cleanse 1 debuff and gain +18% damage for 4 s.
  - Minor: Unburdened Heart (Tâm Nhẹ). +12% heart demon resistance.
  - Minor: Pure Dao Heart (Đạo Tâm Thuần). +2 Dao Heart.

### 3. Không Giữ (Empty-Handed Surge)
- **Small:** `art_speed_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Tay Trắng (Empty Hands): `art_speed_pct` +2.5 · Xuyên Thấu (Unfettered Pierce): `pierce_pct` +2.5 · Tốc Phát (Swift Release): `attack_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Empty-Handed Speed (Vô Thủ Tốc Công).** While you have no ward shield, gain +16% art speed and +14% attack.
  - Minor: Unencumbered (Nhẹ Thân). +8% art speed.
  - Minor: Break Barriers (Phá Chấp). +10% pierce.

### 4. Tán Khí (Dispersed Qi Blast)
- **Small:** `attack_pct` +1.5 · `crit_damage_pct` +2.0
- **Stat notables:** Tán Linh (Scatter Qi): `attack_pct` +2.5 · Chấn Nổ (Burst Shock): `crit_damage_pct` +3.0 · Phóng Xuất (All-Out Cast): `pierce_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Burn Buffs for Force (Tán Tầng Hóa Kình).** Every 3 arts you fire, consume 1 of your elemental buff stacks to deal +28% damage on that art.
  - Minor: Open-Handed (Hào Phóng). +10% attack.
  - Minor: Light Body Ward (Hộ Thể Nhẹ). +8% body shield.

### 5. Thanh Tĩnh (Serene Renunciation)
- **Small:** `body_shield_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Tâm Tĩnh (Still Mind): `tam_ma_resist_pct` +2.5 · Thân Tịnh (Clean Vessel): `body_shield_pct` +2.5 · Buông Mà Vững (Calm in Loss): `dao_tam` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Renewal After Release (Xả Hậu Hồi Xuân).** When your shield breaks, heal 5% max health (once per 5 s).
  - Minor: Unclenched (Thả Lỏng). +10% status resistance.
  - Minor: Detached Seclusion (Bế Quan Tĩnh). Gain +5% breakthrough success chance after shedding heart demon.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Great Renunciation Burst (Đại Xả Bạo Phát)** | keystone | Every 8 s, gain a 10% max-health ward shield; when you fire an art, release the ward to deal a heavy burst hit (c_trig 0.85, once per 5 s) | Your ward shields decay 50% faster | Xả Tráo |
| **Shatter the Vessel, Keep the Edge (Phá Khí Lưu Phong)** | keystone | Whenever you cleanse a debuff or lose a shield, gain +30% critical damage and +15% pierce for 5 s | Your maximum ward shield capacity is reduced by 20% | Buông Bỏ |
| **Empty-Handed Enlightenment (Không Thủ Ngộ Đạo)** | keystone | While you have 0 ward shield and 0 elemental buff stacks, deal +28% more damage and gain +20% art speed | You cannot retain elemental buff stacks longer than 4 s | Không Giữ |

## Rivalries & Synergies

- **Rival:** `tham` (*Bottomless Siphon*) vs `xa_renounce` (*Great Renunciation Burst*) — hoarding every drop of qi and ward vs shattering reserves for burst release.
- **Synergies:** Pairs well with fast-casting art builds and self-shielding cycles.

## World Trial

- **`ev_dao_trial_xa_renounce`** (`on_breakthrough` at `mountain`, `sect`, `shrine`): A split jade bowl on a wind-swept ridge radiating weightless clarity. Offers Glimpse (`xa_renounce`), Resonance (+1 tree point), Dao Slip (`xa_renounce`), or leaving it undisturbed.
