# 208 · Dương Viêm Đạo · *Thái Dương Viêm Quang* (Way of Solar Corona)

> **Category:** `element` · **Gating:** `{'elements': {'hoa': 30}}` · **Silhouette:** `sil_nhat_duong`
> **Road:** Viêm Dương Lộ (`attack_pct` +2.0)
> **Theme stats:** `attack_pct`, `accuracy_pct`, `crit_chance_pct`, `crit_damage_pct`, `resist_pen_pct`, `art_speed_pct`, `element_affinity_pct`, `pierce_pct`

## Fantasy & Core Loop

Blinding solar corona bursts, heat haze pressure, and radiant flares that pierce shadow and stealth.

## Facets

### 1. Quang Hoàn (Solar Corona)
- **Small:** `attack_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Nhật Quang (Sunlight): `attack_pct` +2.5 · Chói Mắt (Dazzling Ray): `accuracy_pct` +2.5 · Vầng Hào Quang (Corona Ring): `attack_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Corona Flare (Nhật Viêm Chói Lòa).** Every 4 hits apply Blinded for 2 s and Heat Haze for 4 s.
  - Minor: Unblinking Sun (Mắt Mặt Trời). +12% accuracy.
  - Minor: Radiant Edge (Lưỡi Quang Viêm). +8% attack.

### 2. Thiêu Quang (Searing Radiance)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Điểm Cháy (Sunspot): `crit_chance_pct` +2.5 · Quang Bạo (Solar Burst): `crit_damage_pct` +3.0 · Nhiệt Liệt (Fierce Heat): `attack_pct` +1.5, `crit_damage_pct` +2.0
- **Effects:**
  - **Major: Solar Prominence (Thái Dương Bộc Phát).** Crits against Blinded or Heat Haze foes deal +24% crit damage.
  - Minor: Sunspot Spark (Tia Nắng Gắt). +4% crit chance.
  - Minor: Blinding Glare (Ánh Nắng Thiêu). Crits apply Heat Haze for 3 s (once per 1.5 s).

### 3. Phá Ám (Shadow-Piercing)
- **Small:** `resist_pen_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Xuyên Màn Đêm (Pierce the Dark): `resist_pen_pct` +2.5 · Thương Nắng (Sun-Lance): `pierce_pct` +2.5 · Chính Ngọ (High Noon): `accuracy_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Noon-Day Truth (Chính Ngọ Phá Ảnh).** Against Veiled foes, your hits cannot be evaded and gain +15% resist penetration.
  - Minor: Burn the Veil (Thiêu Màn Sương). When you fire an art against a Heat Haze foe, strip 1 buff (once per 2.5 s).
  - Minor: Sunburst Lance (Mũi Thương Nắng). +10% pierce.

### 4. Nhật Tâm (Solar Core)
- **Small:** `art_speed_pct` +1.5 · `element_affinity_pct` +1.5
- **Stat notables:** Nhịp Thái Dương (Solar Cadence): `art_speed_pct` +2.5 · Thuần Dương (Pure Yang): `element_affinity_pct` +2.5 · Quang Tốc (Light Speed): `art_speed_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Solar Pulse (Nhật Mạch Tuần Hoàn).** Every 3 pulses, gain +12% art speed and +10% fire damage for 3 s.
  - Minor: Solar Rhythm (Vòng Quay Nhật). +8% art speed.
  - Minor: Sun-Dried Herbs (Phơi Nắng Dược Thảo). +10% herb growth yield.

### 5. Viêm Giáp (Corona Mantle)
- **Small:** `attack_pct` +1.5 · `resist_pen_pct` +1.0
- **Stat notables:** Áo Lửa (Flame Cloak): `resist_pen_pct` +2.5 · Nắng Cháy (Scorching Aura): `attack_pct` +2.5 · Dương Khí (Yang Surge): `element_affinity_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Radiant Mantle (Viêm Quang Hộ Thân).** When hit, apply Heat Haze to the attacker for 3 s and deal 25% return damage (once per 1.5 s).
  - Minor: Seared Air (Không Khí Nóng). +10% resist penetration.
  - Minor: Warm Surge (Dương Hồi). When you fire an art, restore 2% max linh lực (once per 2 s).

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Blazing Zenith (Chính Ngọ Chiếu Diệu)** | keystone | Blinded foes cannot evade your attacks and take +20% fire damage. | Your max health is reduced by 10% | Quang Hoàn |
| **Supernova Corona (Siêu Tân Tinh Viêm)** | keystone | Every 5th hit against a Heat Haze foe triggers a free fire flare (c_trig 0.45, once per 2 s). | Your evade is reduced by 15% | Thiêu Quang |
| **All-Seeing Solar Eye (Thái Dương Phá Huyễn)** | keystone | Your hits bypass 30% of ward shields and your crits strip 1 buff (once per 2 s). | Your healing taken is reduced by 20% | Phá Ám |

## Rivalries & Synergies

- **Rival:** `suong` (*Hoarfrost Shatter-Seal*) vs `nhat_duong` (*Blazing Zenith*)

## World Trial

- **`ev_dao_trial_nhat_duong`** (`on_arrive` at `desert`, `mountain`, `sect`): Đài Nhật Quỹ giữa nắng trưa chói lòa. Offers Glimpse (`nhat_duong`), Resonance (+1 tree point), Dao Slip (`nhat_duong`), or a quiet departure.
