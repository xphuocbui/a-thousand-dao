# 269 · Khát Vọng Đạo · *Nghịch Cảnh Bùng Cháy* (Way of Burning Aspiration)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_khat_vong`
> **Road:** Khát Vọng Lộ (`attack_pct` +2.0)
> **Theme stats:** `attack_pct`, `crit_chance_pct`, `crit_damage_pct`, `basic_speed_pct`, `art_speed_pct`, `khi_huyet_pct`, `cultivation_speed_pct`, `dao_tam`

## Build directions

1. **Below-Half Crucible.** Activate *Crucible Surge* and *Desperate Counter-Flame* below 50% health for massive attack, speed, and crit spikes.
2. **Wound-Fueled Tempo.** Convert incoming hits below 60% health into linh lực and next-hit damage, feeding *Shatter the Cocoon* art bursts.
3. **Last-Stand Ascension.** Combine *Clutch Ascension* (35% HP shield) with *Unquenchable Aspiration* (lethal refusal + 6 s overdrive) and *Victory or Ruin* leech.

## Facets

### 1. Chí Lớn (Great Ambition)
- **Small:** `attack_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Khát Đạo (Thirst for the Way): `attack_pct` +2.5 · Chí Bất Khuất (Unbent Will): `dao_tam` +2.5 · Vươn Lên (Reach Higher): `attack_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Crucible Surge (Nghịch Cảnh Bùng Phát).** While below 50% health, gain +20% attack and +15% basic speed.
  - Minor: Smoldering Drive (Nung Nấu). +8% attack.
  - Minor: Relentless Practice (Dốc Sức Tu Luyện). +4% cultivation speed.

### 2. Quyết Liệt (Fierce Resolve)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +2.0
- **Stat notables:** Đánh Cược (All-In Strike): `crit_chance_pct` +2.5 · Lửa Tham Vọng (Fierce Flame): `crit_damage_pct` +3.0 · Bứt Phá (Break the Limit): `attack_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Desperate Counter-Flame (Tuyệt Cảnh Phản Kích).** When your health drops below 50%, gain +18% crit chance and +25% crit damage for 6 s (once per 12 s).
  - Minor: Aspiration Edge (Mũi Nhọn). +6% crit chance.
  - Minor: Recoil Spring (Sức Bật). +12% crit damage.

### 3. Bứt Phá (Breaking Limits)
- **Small:** `basic_speed_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Nhanh Hơn Nữa (Faster Still): `basic_speed_pct` +2.5 · Thúc Giục (Urge the Qi): `art_speed_pct` +2.5 · Không Chùn Bước (Never Falter): `basic_speed_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Surpass the Threshold (Vượt Ngưỡng Sinh Tử).** Every 20% health you are missing grants +8% art speed and +6% attack.
  - Minor: Racing Pulse (Nhịp Tim Gấp). +8% basic speed.
  - Minor: Hasty Cast (Phát Chiêu Nhanh). +8% art speed.

### 4. Cương Nhẫn (Iron Grit)
- **Small:** `khi_huyet_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Chịu Đòn Tiến Lên (Advance Through Blows): `khi_huyet_pct` +2.5 · Cắn Răng (Clenched Jaw): `attack_pct` +2.5 · Sức Sống Mãnh Liệt (Fierce Vitality): `khi_huyet_pct` +1.5, `dao_tam` +1.5
- **Effects:**
  - **Major: Wounds Fuel the Fire (Thương Tích Thành Lửa).** When you take damage while below 60% health, restore 3% max linh lực and gain +10% damage on your next hit (once per 2 s).
  - Minor: Hot Blood (Máu Nóng). +8% maximum health.
  - Minor: Fierce Presence (Khí Thế Bức Người). Boosts breakthrough momentum when attempting risky realm advances.

### 5. Thăng Hoa (Ascendant Spark)
- **Small:** `attack_pct` +1.5 · `crit_damage_pct` +2.0
- **Stat notables:** Chạm Đỉnh (Touch the Peak): `crit_damage_pct` +3.0 · Khát Khao Đột Phá (Breakthrough Hunger): `cultivation_speed_pct` +1.5, `dao_tam` +1.5 · Tia Sáng Cuối (Last Spark): `crit_chance_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Clutch Ascension (Nhất Niệm Thăng Hoa).** When you drop below 35% health, gain a 14% max health shield for 4 s and immediately reset art cadence (once per fight).
  - Minor: Refuse Defeat (Không Chịu Thua). +10% crit damage.
  - Minor: Inner Furnace (Lửa Lòng). +20% linh lực gained on crits.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Unquenchable Aspiration (Khát Vọng Bất Diệt)** | keystone | Once per fight at lethal damage, refuse defeat at 10% max health, gain +30% attack and +25% speed for 6 s | You take 10% more damage while above 70% health | Chí Lớn |
| **Victory or Ruin (Bất Thành Nhân Tắc Thành Quỷ)** | keystone | Below 50% health, your hits gain +25% crit chance and leech 8% of damage dealt as health | Your healing from regeneration is halved | Quyết Liệt |
| **Shatter the Cocoon (Phá Kén Thành Điệp)** | keystone | Each art fired while below 60% health deals +28% more damage and triggers a free follow-up strike (`c_trig` 0.40, once per 3 s) | Your art linh lực costs increase by 15% | Bứt Phá |

## Rivalries & Synergies

- **Rival:** `binh_an` (*Ten Thousand Waves Stir Not*) vs `khat_vong` (*Victory or Ruin*) — calm crit-dampening consistency vs desperate low-health crit fury.
- **Synergies:** Pairs strongly with blood-cast, high-crit, and risk-reward burst Ways.

## World Trial

- **`ev_dao_trial_khat_vong`** (`on_tribulation_end` at `mountain`, `ruin`, `wild`): A lightning-charred tree trunk sprouting a vivid flame-red shoot amid cold ash. Offers Glimpse (`khat_vong`), Resonance (+1 tree point), Dao Slip (`khat_vong`), or a resolute departure.
