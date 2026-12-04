# 231 · Giao Đạo · *Thủy Giao Nghịch Lân* (Way of the Flood Dragon)

> **Category:** `companion` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_giao_long`
> **Road:** Giao Long Lộ (`companion_power_pct` +2.0)
> **Theme stats:** `companion_power_pct`, `companion_speed_pct`, `companion_health_pct`, `element_affinity_pct`, `khi_huyet_pct`, `attack_pct`, `resist_pct`, `stack_effect_pct`

## Build directions

1. **Low-Health Reverse Scale.** Drop below 50–60% health to ignite massive companion power, all-resistance surges, and free counter strikes.
2. **Drowned Coiling Pressure.** Stack Drowned and Water debuffs through every 3rd hit and fired art, scaling companion power with Water buff stacks.
3. **River Sovereign Endurance.** Open with a max-health shield and high companion health to weather heavy burst while the flood dragon ramps up.

## Facets

### 1. Thủy Lân (Flood Scales)
- **Small:** `companion_health_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Thủy Giáp (River Scale): `companion_health_pct` +2.5 · Hàn Lân (Deep-Current Hide): `resist_pct` +2.5 · Giao Bì (Dragon-Hide): `companion_health_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Abyssal Scale Surge (Thủy Lân Hộ Thân).** While below 60% health, gain +22% companion power and +15% all resistances.
  - Minor: River Hide (Giáp Sông Sâu). +10% companion health.
  - Minor: Deep-Current Shell (Vảy Lạnh). +8% all resistances.

### 2. Long Cuộn (Coiling Surge)
- **Small:** `companion_power_pct` +1.5 · `companion_speed_pct` +1.5
- **Stat notables:** Triều Cuộn (Tidal Coil): `companion_power_pct` +2.5 · Ngầm Kích (Undertow Strike): `companion_speed_pct` +2.5 · Giao Vĩ (Dragon Tail): `companion_power_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Tidal Coil (Giao Long Triều Cuộn).** Every 3rd hit you land applies 1 Drowned stack for 4 s (once per 1.5 s) and grants +10% companion speed for 4 s.
  - Minor: Undertow Fang (Nanh Ngầm). +10% companion power.
  - Minor: Riverbed Stalk (Rình Đáy Sông). +8% companion speed.

### 3. Nghịch Lân (Reverse Scale)
- **Small:** `attack_pct` +1.5 · `khi_huyet_pct` +1.5
- **Stat notables:** Nộ Huyết (Boiling Blood): `attack_pct` +2.5 · Huyết Mạch (Dragon Vein): `khi_huyet_pct` +2.5 · Cuồng Giao (Raging Flood): `companion_power_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Wrath of the Reverse Scale (Nghịch Lân Bạo Nộ).** When you take a hit while below 50% health, gain +18% damage and +18% companion power for 5 s (once per 4 s).
  - Minor: Bloodied Surge (Huyết Kích). +12% damage while below 50% health.
  - Minor: Scalding Vein (Mạch Nóng). +10% attack.

### 4. Hô Triều (Tide-Calling)
- **Small:** `element_affinity_pct` +1.5 · `stack_effect_pct` +1.5
- **Stat notables:** Thủy Nguyên (Water Source): `element_affinity_pct` +2.5 · Trùng Triều (Layered Tide): `stack_effect_pct` +2.5 · Bão Vũ (Monsoon Gust): `element_affinity_pct` +1.5, `companion_speed_pct` +1.5
- **Effects:**
  - **Major: Floodgate Roar (Hô Triều Phá Đê).** When you fire an art, apply 1 Water debuff stack to the foe and gain 1 Water buff stack (once per 2.5 s).
  - Minor: Drenched Scales (Vảy Đẫm Nước). +12% stack effect.
  - Minor: Monsoon Breath (Hơi Mưa Bão). +10% stack duration.

### 5. Hóa Giao (Dragon Ascension)
- **Small:** `companion_power_pct` +1.5 · `khi_huyet_pct` +1.5
- **Stat notables:** Long Uy (Dragon Authority): `companion_power_pct` +2.5 · Hồng Thủy (Deluge Heart): `khi_huyet_pct` +2.0, `resist_pct` +1.0 · Giao Đàm (Abyssal Pool): `companion_health_pct` +1.5, `stack_effect_pct` +1.5
- **Effects:**
  - **Major: River Sovereign's Pact (Hà Bá Giao Minh).** At fight start, gain a 12% max health shield and +15% companion power for 8 s.
  - Minor: Beast Kinship (Linh Thú Giao Cảm). +15% taming chance for spirit beasts.
  - Minor: Storm-Swollen Heart (Bão Tâm). +8% max health.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Flood Dragon Breaks the Dam (Giao Long Phá Đê)** | keystone | While below 45% health, gain +40% companion power and +25% companion speed | Healing received is reduced by 20% | Long Cuộn |
| **Crimson Reverse Scale (Xích Huyết Nghịch Lân)** | keystone | Whenever you are wounded, loose a free counter hit (`c_trig` 0.55, once per 1.2 s) and apply 1 Drowned stack | All resistances are reduced by 12% | Nghịch Lân |
| **Ancestral River Transformation (Cổ Hà Hóa Long)** | keystone | Each Water buff stack grants +6% companion power (up to 6 stacks); your attacks gain +15% resistance penetration | Escape chance is reduced by 25% | Hóa Giao |

## Rivalries & Synergies

- **Rival:** `giao_long` (*Flood Dragon Breaks the Dam*) vs `ngoc_tho` (*Immortal Elixir of the Moon Hare*) — reckless low-health ferocity vs serene sustain and healing.
- **Synergies:** Pairs naturally with Water-elemental arts, Drowned/stacking builds, and self-damaging or low-HP berserker setups.

## World Trial

- **`ev_dao_trial_giao_long`** (`on_discover` at `lake`, `ruin`, `secret_realm`): A shield-sized dark-cerulean dragon scale humming beneath murky water. Offers Glimpse (`giao_long`), Resonance (+1 tree point), Dao Slip (`giao_long`), or a quiet departure.
