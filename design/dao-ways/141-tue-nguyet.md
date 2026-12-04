# 141 · Tuế Nguyệt Đạo · *Tuế Nguyệt Trường Lưu* (Way of Passing Years)

> **Category:** `heaven` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_tue_nguyet`
> **Road:** Tuế Nguyệt Lộ (`timer_resist_pct` +2.0)
> **Theme stats:** `timer_resist_pct`, `status_duration_pct`, `stack_duration_pct`, `linh_luc_regen_pct`, `resist_pct`, `lifespan_pct`, `cultivation_speed_pct`, `soul_res_pct`

## Build directions

1. **Temporal Attrition.** Inflict Withering, Stagnation, and Slowed Time while stretching debuff and stack durations with Erosion of Ages.
2. **Ripening Year-Rings.** Weather early bursts with timer resistance and scale attack, defense, and art speed across combat pulses.
3. **Longevity & Endurance.** Sustain through Undying Calendar healing and extended lifespan vitality.

## Facets

### 1. Niên Luân (Annual Rings)
- **Small:** `timer_resist_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Trường Kỷ (Patient Era): `timer_resist_pct` +2.5 · Thương Bì (Seasoned Bark): `resist_pct` +2.5 · Tuế Tích (Aged Ring): `timer_resist_pct` +1.5, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Rings of Time (Niên Luân Tích Lũy).** Every 4 s in combat, gain 1 Year-Ring stack (max 6): +4% attack and +3% defense per stack.
  - Minor: Time Anchor (Định Thời). +10% timer resistance.
  - Minor: Weathered Shell (Tuế Giáp). +8% elemental resistance.

### 2. Khô Mộc (Weathering & Withering)
- **Small:** `status_duration_pct` +1.5 · `stack_duration_pct` +1.5
- **Stat notables:** Trường Đông (Long Winter): `status_duration_pct` +2.5 · Hủ Thực (Slow Decay): `stack_duration_pct` +2.5 · Điêu Tàn (Autumn Frost): `status_duration_pct` +1.5, `stack_duration_pct` +1.5
- **Effects:**
  - **Major: Wither of Seasons (Tuế Nguyệt Điêu Linh).** Your hits apply 1 Withering stack for 4 s (once per 2 s).
  - Minor: Cold Dew (Hàn Lộ). +12% status duration.
  - Minor: Falling Leaf (Tàn Diệp). +12% stack duration.

### 3. Trệ Bước (Stagnation)
- **Small:** `timer_resist_pct` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Trầm Sa (Heavy Hourglass): `status_duration_pct` +2.5 · Trần Kính (Dusty Mirror): `soul_res_pct` +2.5 · Ngưng Lưu (Still Current): `timer_resist_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Stillness of Decades (Thập Niên Ngưng Trệ).** Every 7 s, inflict 1 Stagnation stack and 1 Slowed Time stack on the foe for 3 s.
  - Minor: Sandglass (Sa Lậu). +10% status chance.
  - Minor: Old Mirror (Cổ Kính). +8% soul resistance.

### 4. Tích Lũy (Ripening Power)
- **Small:** `linh_luc_regen_pct` +1.5 · `stack_duration_pct` +1.5
- **Stat notables:** Tĩnh Lưu (Quiet River): `linh_luc_regen_pct` +2.5 · Trần Niên (Deep Vintage): `stack_duration_pct` +2.5 · Hậu Tích (Deep Reserve): `linh_luc_regen_pct` +1.5, `timer_resist_pct` +1.5
- **Effects:**
  - **Major: Aged Wine Potency (Cửu Niên Trần Nhưỡng).** After 15 s in combat, gain +22% damage and +20% stack duration.
  - Minor: Long Current (Trường Lưu). +10% linh lực regeneration.
  - Minor: Aged Aroma (Trần Hương). +10% stack duration.

### 5. Trường Sinh (Long Years)
- **Small:** `lifespan_pct` +1.5 · `timer_resist_pct` +1.5
- **Stat notables:** Thọ Nguyên (Natural Span): `lifespan_pct` +3.0 · Tịch Tĩnh (Quiet Meditation): `cultivation_speed_pct` +2.0 · Bất Lão (Ageless): `lifespan_pct` +1.5, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Undying Calendar (Tuế Nguyệt Trường Tồn).** Every 6 s, restore 3.5% max HP and +4% max linh lực.
  - Minor: Longevity Breath (Trường Thọ Tức). Extend natural vitality across the years (+8% lifespan).
  - Minor: Peaceful Years (An Tu). +10% timer resistance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Epochal Ascendancy (Thiên Cổ Độc Tôn)** | keystone | Every 4 s, gain +4% art speed and +5% attack (stacks up to 8 times) | During the first 5 s of combat, your damage is reduced by 20% | Niên Luân |
| **Erosion of Ages (Tuế Nguyệt Tàn Thực)** | keystone | Your Withering and debuff durations are increased by 40% and tick damage deals +25% more | Your crit damage is reduced by 30% | Khô Mộc |
| **Frozen Moment (Nhất Niệm Ngưng Thời)** | keystone | Every 8 s, apply 2 Slowed Time stacks to the foe for 3 s and extend their debuffs | Your evade is reduced by 15% | Trệ Bước |

## Rivalries & Synergies

- **Rivals:** `tao_hoa` (*Genesis Lotus*) and `tam_dang` (*Eternal Heart-Lamp*) — withering temporal erosion vs creative genesis and unquenchable inner light.
- **Synergies:** Pairs naturally with over-time curse/poison builds and late-scaling `hanh_lo` setups.

## World Trial

- **`ev_dao_trial_tue_nguyet`** (`on_fight_end` at `ruin`, `herb_valley`, `shrine`): An ancient four-season tree sprouting spring buds on one side while shedding autumn leaves on the other. Offers Glimpse (`tue_nguyet`), Resonance (+1 tree point), Dao Slip (`tue_nguyet`), or quiet departure.
