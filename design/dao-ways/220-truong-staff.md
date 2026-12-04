# 220 · Trượng Đạo · *Thiền Trượng Trấn Địa* (Way of the Zen Scepter)

> **Category:** `arms` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_truong_staff`
> **Road:** Thiền Trượng Lộ (`defense_pct` +2.0)
> **Theme stats:** `defense_pct`, `status_resist_pct`, `block_rating`, `khi_huyet_pct`, `resist_pct`, `attack_pct`, `healing_pct`, `dao_tam`

## Build directions

1. **Earth-Planting Ring.** Every 4th hit triggers *Earth-Planting Shock Ring* (+12% defense, Pressed), anchoring into *Scepter Anchoring Mountains* for unmoved stability and 16% damage reduction.
2. **Purifying Chime.** Periodically cleanse debuffs and heal with *Purifying Scepter Ring*, turning every cleanse into a 35% shock-ring counter and 5% heal under *World-Pacifying Golden Rings*.
3. **Subduing Staff.** Strip enemy buffs on hit via *Demon-Subduing Scepter Blow* and *Unshaken Subduing Scepter*.

## Facets

### 1. Chạm Địa (Earth-Planting Ring)
- **Small:** `defense_pct` +2.5 · `khi_huyet_pct` +3.5
- **Stat notables:** Cắm Trượng (Plant the Scepter): `defense_pct` +3.0 · Rễ Đất (Earth-Bound Root): `khi_huyet_pct` +3.0 · Chấn Địa (Ground Shock): `attack_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Earth-Planting Shock Ring (Tích Trượng Chấn Địa).** Every 4th hit plants the scepter into the earth, granting +12% defense for 4 s and applying 1 Pressed stack to the foe.
  - Minor: Weighted Ferrule (Đầu Trượng Nặng). +8% defense.
  - Minor: Bedrock Stance (Thế Bàn Thạch). +6% max health.

### 2. Khuyến Hóa (Pacifying Ring)
- **Small:** `defense_pct` +2.5 · `status_resist_pct` +5.0
- **Stat notables:** Vòng Thiền (Zen Ring): `status_resist_pct` +3.0, `defense_pct` +1.5 · Tĩnh Khí (Still Breath): `defense_pct` +3.0 · An Định (Calm Center): `status_resist_pct` +2.0, `defense_pct` +1.5
- **Effects:**
  - **Major: Purifying Scepter Ring (Kim Hoàn Tịnh Hóa).** Every 6 s, the scepter rings chime to cleanse 1 debuff from you and restore 4% max health.
  - Minor: Untainted Mind (Tâm Bất Nhiễm). +12% status resistance.
  - Minor: Steady Dao Heart (Đạo Tâm Vững). +3 dao tam.

### 3. Thiền Thủ (Staff Barrier)
- **Small:** `block_rating` +5.0 · `defense_pct` +2.0
- **Stat notables:** Hoành Trượng (Cross-Staff Guard): `block_rating` +3.0 · Che Thân (Scepter Bulwark): `defense_pct` +3.0 · Vững Vàng (Unshaken Frame): `block_rating` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Mountain-Settling Staff Guard (Hoành Trượng Định Sơn).** When you block an attack, gain 5% max health as body shield and reduce incoming damage by 10% for 3 s (once per 2 s).
  - Minor: Ironwood Shaft (Cán Gỗ Thiết). +10% block rating.
  - Minor: Steady Recovery (Hộ Mệnh). +10% healing.

### 4. Hàng Ma (Subduing Strike)
- **Small:** `attack_pct` +2.5 · `defense_pct` +2.0
- **Stat notables:** Phá Tà (Dispel Illusions): `attack_pct` +3.0 · Chính Khí (Righteous Aura): `attack_pct` +2.5, `resist_pct` +2.0 · Trượng Nặng (Subduing Blow): `attack_pct` +2.0, `block_rating` +1.5
- **Effects:**
  - **Major: Demon-Subduing Scepter Blow (Hàng Ma Tích Trượng).** Your hits against foes with buffs strip 1 buff stack and deal +18% damage (once per 3 s).
  - Minor: Heavy Scepter Sweep (Trọng Lực Trượng). +8% attack.
  - Minor: Staff-Ward Aegis (Kháng Tà). +10% resistance.

### 5. Vân Du (Pilgrim Stride)
- **Small:** `khi_huyet_pct` +3.5 · `status_resist_pct` +5.0
- **Stat notables:** Bước Thiền (Pilgrim Pace): `khi_huyet_pct` +3.5 · Thân Tĩnh (Composed Step): `status_resist_pct` +4.5 · Dưỡng Sinh (Vital Endurance): `healing_pct` +2.0, `defense_pct` +1.0
- **Effects:**
  - **Major: Ten-Thousand-Li Pilgrim Step (Vạn Lý Thiền Hành).** Every pulse, if you have not been stunned or silenced, gain +2% attack and +2% defense (stacks up to 6 times).
  - Minor: Quiet Breath (Tịnh Tâm Dưỡng Khí). +8% healing.
  - Minor: Wandering Pilgrim (Hành Cước Tăng). Gain +10% travel speed on the world map.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Scepter Anchoring Mountains (Trượng Trấn Sơn Hà)** | keystone | You become unmoved against knockback/displacement and take 16% less damage while above 50% health | Your evade is set to 0% | Chạm Địa |
| **World-Pacifying Golden Rings (Tịnh Thế Kim Hoàn)** | keystone | Whenever you cleanse a debuff, unleash a shock ring dealing 35% return damage and healing 5% max health (once per 2 s) | Your critical damage is reduced by 25% | Khuyến Hóa |
| **Unshaken Subduing Scepter (Bất Động Minh Vương Trượng)** | keystone | Every 5th hit triggers a heavy shockwave (`c_trig` 0.55) that strips 1 buff and applies Stagnation for 3 s | Your basic speed is reduced by 10% | Hàng Ma |

## Rivalries & Synergies

- **Rival:** `truong_staff` (*Scepter Anchoring Mountains*) vs `tieu_dart` (*First Dart Decides the Duel*) — immovable attrition vs opening burst.
- **Synergies:** Pairs naturally with cleanse/heal sustains and buff-stripping control builds.

## World Trial

- **`ev_dao_trial_truong_staff`** (`on_breakthrough` at `sect`, `mountain`, `herb_valley`): A black-iron nine-ring zen scepter planted before an ancient stone hermitage. Offers Glimpse (`truong_staff`), Resonance (+1 tree point), Dao Slip (`truong_staff`), or a calm departure.
