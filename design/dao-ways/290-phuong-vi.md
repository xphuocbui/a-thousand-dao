# 290 · Phương Vị Đạo · *Bát Phương Di Hình* (Way of Spatial Bearings)

> **Category:** `heaven` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_phuong_vi`
> **Road:** Bát Phương Lộ (`evade_pct` +2.0)
> **Theme stats:** `evade_pct`, `accuracy_pct`, `art_speed_pct`, `basic_speed_pct`, `escape_pct`, `travel_speed_pct`, `crit_chance_pct`, `pierce_pct`

## Build directions

1. **Evade-to-Counter.** Turn every successful dodge into stacked accuracy, crit chance, free counter strikes, and linh lực recovery.
2. **Vector Precision.** Convert missed attacks (`was_evaded`) into guaranteed-crit, high-accuracy follow-ups and ward-bypassing 3rd-hit bursts.
3. **Spatial Mirage.** Layer tick evasion, spatial decoys, and guaranteed escape to slip past lethal pressure.

## Facets

### 1. Bát Phương (Eight Bearings)
- **Small:** `evade_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Chính Bắc (True North): `accuracy_pct` +2.5 · Chuyển Hướng (Angle Shift): `evade_pct` +2.5 · Bát Quái Bộ (Eight-Bearing Step): `evade_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Eight-Bearing Shift (Bát Phương Chuyển Ảnh).** When you evade an attack, gain +15% accuracy and +12% crit chance for 4 s (stacks up to 2 times).
  - Minor: True North (Định Bắc). +12% accuracy.
  - Minor: Side-Step Bearing (Nghiêng Góc). +6% evade.

### 2. Thời Không (Blink Step)
- **Small:** `art_speed_pct` +1.5 · `escape_pct` +2.0
- **Stat notables:** Thuấn Bộ (Blink Stride): `art_speed_pct` +2.5 · Thoát Vây (Horizon Slip): `escape_pct` +3.0 · Đoản Kính (Shortened Path): `art_speed_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Spatial Blink Counter (Súc Địa Phản Kích).** When you evade an attack, trigger a counter strike and restore 4% max linh lực (once per 1.5 s).
  - Minor: Shortened Step (Rút Ngắn Khoảng). +10% art cast speed.
  - Minor: Slip the Horizon (Lách Chân Trời). Move faster when traveling across regions.

### 3. Xạ Cự (Vector Precision)
- **Small:** `accuracy_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Góc Nhọn (Sharp Angle): `pierce_pct` +2.5 · Đường Ngắm (Sightline): `accuracy_pct` +2.5 · Xuyên Góc (Vector Pierce): `pierce_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Vector-Locked Strike (Tất Trúng Phương Vị).** If an attack of yours is evaded, your next hit gains +25% accuracy and is a guaranteed critical strike.
  - Minor: Sharp Angle (Góc Xéo). +10% pierce.
  - Minor: Sightline (Điểm Ngắm). +8% crit chance.

### 4. Dịch Chuyển (Phase Shift)
- **Small:** `evade_pct` +1.5 · `basic_speed_pct` +1.5
- **Stat notables:** Phong Vị (Wind Bearing): `basic_speed_pct` +2.5 · Ảo Vị (Mirage Axis): `evade_pct` +2.5 · Hư Bộ (Phase Step): `evade_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Mirage Bearing (Huyễn Vị Phân Thân).** At fight start, leave 1 spatial decoy behind and gain +15% evasion against periodic ticks.
  - Minor: Wind-Bearing (Gió Đổi Chiều). +10% basic attack speed.
  - Minor: Elusive Axis (Trục Lệch). +12% timer resistance.

### 5. Định Vị (Fixed Axis)
- **Small:** `crit_chance_pct` +1.5 · `travel_speed_pct` +2.0
- **Stat notables:** Mắt La Bàn (Compass Eye): `crit_chance_pct` +2.0 · Đường Sao (Star-Chart Road): `travel_speed_pct` +3.0 · Hội Điểm (Axis Convergence): `accuracy_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Zero-Point Alignment (Quy Không Định Vị).** Every 3rd hit you land deals +20% damage and gains +15% ward bypass.
  - Minor: Compass Eye (Tâm Bàn Định). +15% crit damage.
  - Minor: Star-Chart Path (Tinh Đồ Lộ). Reveal safer routes while charting the world map.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Nine-Palace Spatial Reversal (Cửu Cung Đảo Ảnh)** | keystone | When you evade, unleash a free hit, gain a 5% max health shield, and restore 5% max linh lực (once per 1.5 s) | Defense reduced by 12% | Bát Phương |
| **Void-Bearing Blink (Hư Không Thuấn Bộ)** | keystone | Gain +18% evade, +20% tick evade, and guaranteed escape | Cannot block | Thời Không |
| **Absolute Vector Convergence (Vạn Hướng Quy Nhất)** | keystone | Gain +30% accuracy, +20% ward bypass, and every 4th hit is a guaranteed crit | Healing taken reduced by 15% | Xạ Cự |

## Rivalries & Synergies

- **Rival:** `ngoc_ty` (*Eternal Earth-Anchor Seal*) vs `phuong_vi` (*Void-Bearing Blink*) — immovable earth anchor vs pure spatial evasion.
- **Synergies:** Pairs naturally with fast-hitting arms Ways and evasion-counter builds.

## World Trial

- **`ev_dao_trial_phuong_vi`** (`on_secret_realm` at `secret_realm`, `ruin`, `mountain`): A bronze eight-bearing compass hovering unsupported in a quiet corner of a secret realm. Offers Glimpse (`phuong_vi`), Resonance (+1 tree point), Dao Slip (`phuong_vi`), or a cautious withdrawal.
