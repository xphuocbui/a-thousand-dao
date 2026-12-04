# 228 · Thực Đạo · *Linh Trù Dưỡng Chân* (Way of Spiritual Cuisine)

> **Category:** `craft` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_bep_cook`
> **Road:** Linh Trù Lộ (`healing_pct` +2.5)
> **Theme stats:** `healing_pct`, `healing_taken_pct`, `pill_effect_pct`, `pill_quality_chance`, `alchemy_success`, `health_regen_pct`, `khi_huyet_pct`, `stack_duration_pct`

## Build directions

1. **Simmering Sustenance.** Combine periodic 3–4 s cauldron heals with +20%–35% health regeneration and buff duration extension.
2. **Pill-Banquet Synergy.** Burn pills to double their healing burst while gaining temporary damage dampening, healing taken, and shields.
3. **Five-Flavor Cleansing.** Maintain 2+ active buff stacks for resistances while periodically cleansing debuffs.

## Facets

### 1. Văn Hỏa (Simmering Flame)
- **Small:** `health_regen_pct` +1.5 · `stack_duration_pct` +1.5
- **Stat notables:** Lửa Nhỏ (Gentle Ember): `health_regen_pct` +2.5 · Ủ Ấm (Keep Warm): `stack_duration_pct` +2.5 · Hơi Nồi (Cauldron Steam): `health_regen_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Simmering Cauldron Warmth (Văn Hỏa Dưỡng Đỉnh).** Every 4 s, heal 3% of your max health and gain 1 Fire buff stack.
  - Minor: Warm Hearth (Than Ấm). +14% health regeneration.
  - Minor: Seal the Steam (Giữ Hơi). +12% buff stack duration.

### 2. Linh Thiện (Spirit Broth)
- **Small:** `healing_pct` +1.5 · `healing_taken_pct` +1.5
- **Stat notables:** Canh Linh Thảo (Herb Broth): `healing_pct` +2.5 · Hấp Thu Trọn (Full Absorption): `healing_taken_pct` +2.5 · Dưỡng Vị (Nourishing Taste): `healing_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Spirit-Broth Nourishment (Linh Thiện Tẩm Bổ).** Whenever you burn a pill or heal, gain +12% healing taken and a 4% max-health shield for 4 s (once per 4 s).
  - Minor: Rich Stock (Nước Dùng Đậm). +12% healing.
  - Minor: Warm Stomach (Ấm Bụng). +12% healing taken.

### 3. Ngọc Ẩm (Jade Elixir)
- **Small:** `stack_duration_pct` +1.5 · `pill_effect_pct` +1.5
- **Stat notables:** Chén Ngọc (Jade Cup): `stack_duration_pct` +2.5 · Rượu Linh (Spirit Brew): `pill_effect_pct` +2.5 · Hương Thơm (Fragrant Vapor): `stack_duration_pct` +1.5, `healing_taken_pct` +1.5
- **Effects:**
  - **Major: Jade-Elixir Sip (Ngọc Ẩm Dẫn Khí).** Whenever you gain a buff stack, restore 1.5% max linh lực (once per 1.5 s).
  - Minor: Lingering Flavor (Dư Vị). +10% buff stack duration.
  - Minor: Clear-Mind Tea (Trà Tỉnh Thần). +10% linh lực regeneration.

### 4. Tinh Hoa (Culinary Essence)
- **Small:** `alchemy_success` +1.5 · `pill_quality_chance` +1.5
- **Stat notables:** Chọn Nguyên Liệu (Select Ingredients): `alchemy_success` +2.5 · Nêm Đúng Độ (Perfect Seasoning): `pill_quality_chance` +2.5 · Hòa Ngũ Vị (Five-Flavor Harmony): `pill_effect_pct` +1.5, `alchemy_success` +1.5
- **Effects:**
  - **Major: Five-Flavor Harmony (Ngũ Vị Điều Hòa).** While you hold 2 or more buff stacks, gain +12% all resistances and +10% damage dampening.
  - Minor: Skilled Hearth (Bếp Lửa Khéo). +10% cooking and alchemy success.
  - Minor: Refined Essence (Tinh Chế Vị). +8% chance of higher-quality pills and dishes.

### 5. Dưỡng Tuệ (Nourishing Banquet)
- **Small:** `khi_huyet_pct` +1.5 · `health_regen_pct` +1.5
- **Stat notables:** Bát Bửu (Eight-Treasure Dish): `khi_huyet_pct` +2.5 · Tĩnh Dưỡng (Quiet Nourishment): `health_regen_pct` +2.5 · Trường Thọ Thiện (Longevity Broth): `khi_huyet_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Nourishing Banquet Cleanse (Linh Trù Tịnh Tạng).** On fight start, gain +20% health regeneration for the fight and cleanse 1 debuff every 6 s.
  - Minor: Clear the Palate (Giải Ngấy). +10% status resistance.
  - Minor: Detoxifying Broth (Kháng Độc Thực). +12% pill poison resistance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Simmering Cauldron Sustenance (Văn Hỏa Dưỡng Chân Đỉnh)** | keystone | Every 3 s, heal 3% of your max health and extend your buff stack durations by +20% | Reduces critical chance by 6% | Văn Hỏa |
| **Immortal Banquet Elixir (Bát Trân Linh Dược Yến)** | keystone | Burning a pill grants +12% damage dampening and +20% healing taken for 5 s, plus doubles its healing burst | Reduces attack speed by 8% | Linh Thiện |
| **Nine-Tripod Spirit Feast (Cửu Đỉnh Dưỡng Sinh Yến)** | keystone | On fight start, gain +35% health regeneration and cleanse 1 debuff every 5 s | Cannot gain more than 10% evade from buffs | Dưỡng Tuệ |

## Rivalries & Synergies

- **Rival:** `bep_cook` (*Simmering Cauldron Sustenance*) vs `than_moc` (*World-Tree Iron-Bark Mantle*).
- **Synergies:** Ideal partner for alchemy/pill builds and buff-stacking sustain strategies.

## World Trial

- **`ev_dao_trial_bep_cook`** (`on_arrive` at `town`, `market`, `sect`): A simmering earthen pot of five-herb spirit broth in a quiet inn. Offers Glimpse (`bep_cook`), Resonance (+1 tree point), Dao Slip (`bep_cook`), or a quiet departure.
