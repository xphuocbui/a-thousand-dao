# 243 · Thanh Tịnh Đạo · *Thanh Tịnh Bất Nhiễm* (Way of Immaculate Purity)

> **Category:** `soul` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_thanh_tinh`
> **Road:** Thanh Tịnh Lộ (`tam_ma_resist_pct` +2.0)
> **Theme stats:** `dao_tam`, `tam_ma_resist_pct`, `soul_res_pct`, `status_resist_pct`, `timer_resist_pct`, `x_soul`, `healing_pct`, `linh_luc_regen_inc_pct`

## Build directions

1. **Ailment Immunity & Pulse Cleansing.** Cleanse ailments every 2 pulses and on fight start, turning every cleanse into vitality, spirit qi, and `soul_res`.
2. **Pure-Light Exorcism.** Punish buff-heavy and ailment-reliant foes by stripping buffs on crit and firing `0.6x` soul pulses on every cleanse.
3. **Heart-Demon Serenity.** Stack `tam_ma_resist_pct`, `dao_tam`, and `status_resist_pct` for tribulation and world-event resilience.

## Facets

### 1. Vô Cấu (Spotless Mind)
- **Small:** `tam_ma_resist_pct` +1.5 · `soul_res_pct` +2.0
- **Stat notables:** Bất Nhiễm (Untainted): `tam_ma_resist_pct` +2.5 · Trừ Ma (Banish Demons): `dao_tam` +2.5 · Tâm Như Thủy (Mind Like Still Water): `dao_tam` +2.0, `soul_res_pct` +2.5
- **Effects:**
  - **Major: Pure-Heart Cleansing (Thanh Tâm Tẩy Trược).** Every 2 pulses, cleanse 1 ailment from yourself; if an ailment is cleansed, restore 2% max vitality.
  - Minor: Spotless Robe (Áo Trắng). +14% status resistance.
  - Minor: Still the Spirit (Định Thần). +15% heart-demon resistance.

### 2. Minh Tịnh (Lucid Calm)
- **Small:** `dao_tam` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Hồn Tĩnh (Quiet Soul): `soul_res_pct` +2.0 · Bất Loạn (Unshaken): `timer_resist_pct` +2.0, `dao_tam` +1.5 · Thanh Phong (Pure Breeze): `tam_ma_resist_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Unshaken Pure Lotus (Bất Động Thanh Liên).** Gain +25% resistance to charm, fear, and possession; whenever you resist or cleanse an ailment, gain +15% soul resistance for 4 s.
  - Minor: Fearless Calm (Vô Úy). +12% timer resistance.
  - Minor: Pure Soul (Tịnh Hồn). +10% soul resistance.

### 3. Linh Tuyền (Pure Spring)
- **Small:** `dao_tam` +1.5 · `linh_luc_regen_inc_pct` +1.5
- **Stat notables:** Cam Lộ (Sweet Dew): `healing_pct` +2.0, `dao_tam` +1.5 · Suối Trong (Clear Spring): `linh_luc_regen_inc_pct` +2.5 · Nhuận Tâm (Moisten the Heart): `tam_ma_resist_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Sweet-Dew Purification (Cam Lộ Tẩy Trần).** When you cleanse an ailment, restore 3% max spirit qi and 3% max vitality (once per 3 s).
  - Minor: Lustral Dewdrop (Giọt Sương). +10% healing power.
  - Minor: Wash the Dust (Tẩy Trần). Reduce heart demon accumulation by 20% during world events.

### 4. Trục Tà (Banish Malice)
- **Small:** `x_soul` +1.5 · `tam_ma_resist_pct` +1.5
- **Stat notables:** Phá Mê (Dispel Delusion): `x_soul` +2.5 · Tịnh Quang (Pure Light): `x_soul` +1.5, `soul_res_pct` +1.5 · Chính Khí (Righteous Breath): `dao_tam` +2.0, `tam_ma_resist_pct` +2.0
- **Effects:**
  - **Major: Pure-Light Exorcism (Tịnh Quang Trục Ám).** Your soul hits deal +16% more damage while you have no active ailments, and strip 1 buff on crit (once per 3 s).
  - Minor: Reveal Malice (Chiếu Tà). +10% soul damage.
  - Minor: Serene Poise (Định Tĩnh). +10% spirit qi regeneration rate.

### 5. Viên Mãn (Complete Serenity)
- **Small:** `dao_tam` +2.0 · `tam_ma_resist_pct` +1.5
- **Stat notables:** Viên Dung (Harmonious): `dao_tam` +2.5 · Thường Tịnh (Ever-Still): `soul_res_pct` +2.5 · An Nhiên (At Ease): `tam_ma_resist_pct` +2.0, `x_soul` +1.5
- **Effects:**
  - **Major: Dustless Serenity (Tâm Tịnh Vô Trần).** On fight start, cleanse 2 ailments and gain +15% soul resistance and +15% status resistance for 6 s.
  - Minor: Still Meditation (Tịnh Tọa). +12% pill toxin resistance.
  - Minor: Unclouded Serenity (An Tâm). +10% cultivation speed during tribulations.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **White Lotus Untainted by Mud (Bạch Liên Bất Nhiễm)** | keystone | You are immune to charm, fear, and possession, and gain +20% soul damage whenever you have zero ailments | Your own ailment durations on enemies are reduced by 30% | Vô Cấu |
| **Immaculate Light Shatters Malice (Thanh Tịnh Phá Tà)** | keystone | Every cleanse triggers a pure soul pulse dealing 0.6x soul damage and applying 1 Exposed stack to the enemy | Critical damage is reduced by 20% | Trục Tà |
| **Eternal Stillness (Thường Lạc Ngã Tịnh)** | keystone | On every pulse, gain +4% soul resistance and +4% status resistance (stacks up to 5 times) until you take a critical hit | Art speed is reduced by 10% | Viên Mãn |

## Rivalries & Synergies

- **Rival:** `thanh_tinh` (*White Lotus Untainted by Mud*) vs `kho_vinh` (*One Thought Withers, One Thought Blooms*) — spotless purification vs lingering decay ticks.
- **Synergies:** Pairs naturally with defensive ward builds, tribulation preparation, and anti-curse/anti-charm matchups.

## World Trial

- **`ev_dao_trial_thanh_tinh`** (`on_tribulation_end` at `mountain`, `sect`, `ruin`): A spotless white lotus blooming in a rain-pool upon scorched stone after tribulation clouds part. Offers Glimpse (`thanh_tinh`), Resonance (+1 tree point), Dao Slip (`thanh_tinh`), or a quiet departure.
