# 175 · Chính Đạo · *Quang Minh Chính Đại* (Way of Righteous Orthodoxy)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_chinh`
> **Road:** Chính Khí Lộ (`accuracy_pct` +2.0)
> **Theme stats:** `attack_pct`, `accuracy_pct`, `pierce_pct`, `resist_pct`, `tam_ma_resist_pct`, `soul_res_pct`, `dao_tam`, `block_rating`

## Build directions

1. **Broad-Daylight Pressure.** Strip enemy Dark buffs and punish veiled/evasive foes with unwavering accuracy and Exposed stacks.
2. **Tempered Heart & Cleanse.** Stack status resistance, soul resistance, and heart demon resistance while periodically cleansing debuffs.
3. **Upright Bastion.** Hold above 50% health to sustain Exposed pressure, ward shields, and enhanced healing received.

## Facets

### 1. Quang Minh (Broad Daylight)
- **Small:** `accuracy_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Nhật Chiếu (Sunlit Gaze): `accuracy_pct` +2.5 · Phá Mê (Dispel Mist): `pierce_pct` +2.5 · Quang Chính (Radiant Precision): `accuracy_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Daylight Disperses Guile (Quang Minh Phá Tà).** Your hits strip 1 Dark buff stack from the foe (once per 2 s) and deal +15% damage against veiled or fogged foes.
  - Minor: True Sight (Chính Nhãn). +12% accuracy.
  - Minor: Open Conduct (Hành Sự Quang Minh). Gain +10% sect reputation from missions and upright deeds.

### 2. Chính Khí (Upright Vitality)
- **Small:** `resist_pct` +1.5 · `block_rating` +1.5
- **Stat notables:** Khí Hạo Nhiên (Vast Upright Qi): `resist_pct` +2.5 · Thân Đoan (Steady Posture): `block_rating` +2.5 · Bất Khuất Tâm (Unbent Spirit): `resist_pct` +1.5, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Vast Upright Aura (Hạo Nhiên Chính Khí).** Every 6 s, cleanse 1 debuff and gain +10% all resistances for 4 s.
  - Minor: Ward Off Malice (Đoạn Tà). +8% all resistances.
  - Minor: Steadfast Guard (Vững Như Bàn Thạch). +10 block rating.

### 3. Trung Dung (Unwavering Balance)
- **Small:** `attack_pct` +1.5 · `accuracy_pct` +1.0
- **Stat notables:** Thủ Trung (Hold the Center): `attack_pct` +2.5 · Bất Thiên (Unbiased Strike): `accuracy_pct` +2.0, `pierce_pct` +1.5 · Chuẩn Mực (Measured Edge): `attack_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Unwavering Center (Trung Chính Bất Dịch).** When your hit is evaded, gain +18% accuracy and +12% damage for 4 s.
  - Minor: Grounded Stance (Chân Đứng Vững). +8% attack.
  - Minor: Steady Hand (Không Dao Động). +10% status resistance.

### 4. Luyện Tâm (Tempered Heart)
- **Small:** `tam_ma_resist_pct` +2.0 · `soul_res_pct` +1.5
- **Stat notables:** Tâm Như Gương (Mirror Heart): `tam_ma_resist_pct` +3.0 · Định Thần (Settled Spirit): `soul_res_pct` +2.5 · Đạo Tâm Kiên (Firm Dao Heart): `dao_tam` +2.0
- **Effects:**
  - **Major: Clear Heart Sees True (Minh Tâm Kiến Tính).** When a debuff is applied to you, gain +15% soul resistance and +12% status resistance for 4 s (once per 4 s).
  - Minor: Quiet Heart (Tịnh Tâm). +12% heart demon resistance.
  - Minor: Guard the Soul (Thủ Hồn). +10% soul resistance.

### 5. Thiên Uy (Righteous Authority)
- **Small:** `attack_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Chính Nghĩa (Righteous Might): `attack_pct` +2.5 · Phá Ngụy (Break Falsehood): `pierce_pct` +2.5 · Uy Nghiêm (Solemn Presence): `attack_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Awe-Inspiring Orthodoxy (Chính Khí Lẫm Liệt).** While above 50% health, your hits apply 1 Exposed stack for 3 s (once per 2 s) and deal +10% damage.
  - Minor: Upright Pressure (Áp Đảo). +10% pierce.
  - Minor: Solar Vitality (Dương Khí). +10% healing received while above 50% health.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Broad-Daylight Judgment (Quang Minh Phán Quyết)** | keystone | Your hits ignore enemy evasion bonuses from Veil or Fog and deal +22% damage against foes with Dark buffs | You cannot gain Veiled or stealth bonuses in combat | Quang Minh |
| **Unbending Upright Pillar (Chính Khí Trụ Thiên)** | keystone | Every 4 s in combat, cleanse 1 debuff and gain a 6% max-health ward shield for 4 s | Your critical damage multiplier is reduced by 25% | Trung Dung |
| **Righteous Sun Disperses Shadow (Liệt Nhật Tán Tà)** | keystone | Foes taking your hits have their status resistance reduced by 20% and lose 1 Dark buff stack every 3 s | You deal 12% less damage while below 40% health | Thiên Uy |

## Rivalries & Synergies

- **Rival:** `chinh` (*Broad-Daylight Judgment*) vs `ta_heterodox` (*Forbidden Blood-Covenant*) — upright broad-daylight orthodoxy vs forbidden blood-sacrifice guile.
- **Synergies:** Pairs naturally with light/sword/seal builds that value high accuracy, clean debuff removal, and sustained pressure.

## World Trial

- **`ev_dao_trial_chinh`** (`on_discover` at `sect`, `ruin`, `city`): A white-stone stele standing in unshadowed noon sunlight. Offers Glimpse (`chinh`), Resonance (+1 tree point), Dao Slip (`chinh`), or a respectful departure.
