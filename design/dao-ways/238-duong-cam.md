# 238 · Cổ Sắt Đạo · *Nhị Thập Ngũ Huyền* (Way of the Twenty-Five-String Se)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_duong_cam`
> **Road:** Cổ Sắt Lộ (`art_speed_pct` +2.0)
> **Theme stats:** `art_speed_pct`, `basic_speed_pct`, `status_resist_pct`, `timer_resist_pct`, `dao_tam`, `healing_pct`, `linh_luc_regen_pct`, `soul_res_pct`

## Build directions

1. **Five-Tone Tempo Tuning.** Accelerate both art speed and basic speed on rhythmic pulses while firing echo notes every 3rd art.
2. **Discord-Purging Cleanse.** Stack status resistance, timer resistance, and periodic cleanses to shrug off curses, timers, and soul attacks.
3. **Harmonic Ensemble.** Strip enemy buffs and apply Slowed Time on every art rotation while regenerating health and linh lực.

## Facets

### 1. Ngọc Âm (Jade Chord)
- **Small:** `art_speed_pct` +1.5 · `basic_speed_pct` +1.5
- **Stat notables:** Điều Huyền (Tune Strings): `art_speed_pct` +2.5 · Khoái Nhịp (Brisk Tempo): `basic_speed_pct` +2.5 · Ngọc Chấn (Jade Pluck): `art_speed_pct` +1.5, `linh_luc_regen_pct` +1.5
- **Effects:**
  - **Major: Tuning the Twenty-Five Strings (Điều Nhị Thập Ngũ Huyền).** Every 4 pulses, gain +14% art speed and +10% basic speed for 4 s.
  - Minor: Clear Plucked Note (Âm Gảy Trong). +10% art speed.
  - Minor: Steady Tempo (Nhịp Đều Đặn). +8% basic speed.

### 2. Tịnh Khúc (Cleansing Melody)
- **Small:** `status_resist_pct` +1.5 · `timer_resist_pct` +1.5
- **Stat notables:** Thanh Âm (Pure Tone): `status_resist_pct` +2.5 · Định Thời (Steady Beat): `timer_resist_pct` +2.5 · Giải Tạp (Clear Discord): `status_resist_pct` +1.5, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Discord-Purging Aria (Tẩy Tạp Thanh Khúc).** When you fire an art, cleanse 1 debuff from yourself and gain +10% status resistance for 4 s (once per 2.5 s).
  - Minor: Pure Resonance (Cộng Hưởng Thuần Khiết). +12% status resistance.
  - Minor: Calm String (Dây Đàn Tĩnh Lặng). +12% timer resistance.

### 3. Trấn Hồn (Soul-Steadying Bass)
- **Small:** `soul_res_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Trầm Âm (Deep Bass): `soul_res_pct` +2.5 · Tĩnh Hồn (Steadied Spirit): `dao_tam` +2.0, `soul_res_pct` +1.0 · Hộ Thần (Guard the Mind): `status_resist_pct` +1.5, `timer_resist_pct` +1.5
- **Effects:**
  - **Major: Deep-String Resonance (Trầm Huyền Trấn Hồn).** +20% soul resistance; when you take a soul hit, restore 4% max linh lực (once per 2 s).
  - Minor: Iron Bridge (Ngựa Đàn Sắt). +12% soul resistance.
  - Minor: Zither-Calm Mind (Cầm Tâm Bất Loạn). +12% tâm ma resistance.

### 4. Lưu Thủy (Flowing Water Rhythm)
- **Small:** `healing_pct` +1.5 · `linh_luc_regen_pct` +1.5
- **Stat notables:** Suối Chảy (Mountain Stream): `healing_pct` +2.5 · Dư Âm (Lingering Note): `linh_luc_regen_pct` +2.5 · Ôn Nhu (Gentle Cadence): `healing_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Mountain-Stream Cadence (Cao Sơn Lưu Thủy).** Every 5 pulses, restore 4% max health and 5% max linh lực.
  - Minor: Soothing Echo (Dư Âm Dịu Êm). +12% healing.
  - Minor: Sustained Harmonics (Hòa Âm Bền Bỉ). +12% linh lực regeneration.

### 5. Hợp Tấu (Grand Ensemble)
- **Small:** `art_speed_pct` +1.5 · `timer_resist_pct` +1.5
- **Stat notables:** Ngũ Âm (Five Tones): `art_speed_pct` +2.5 · Định Nhịp (Time Anchor): `timer_resist_pct` +2.5 · Hòa Khí (Harmonic Flow): `linh_luc_regen_pct` +1.5, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Harmonic Convergence (Ngũ Âm Hợp Tấu).** Every 2 arts you fire, apply 1 Slowed Time stack to the foe for 3 s and gain +12% damage for 4 s (once per 3 s).
  - Minor: Resonant Wood (Gỗ Đàn Cộng Hưởng). +10% defense.
  - Minor: Poised Fingers (Ngón Đàn Vững Vàng). +10% max linh lực.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Five-Tone Grand Symphony (Ngũ Âm Đại Tấu)** | keystone | +25% art speed and +18% basic speed; every 3rd art fires an echo note (`c_trig` 0.45) | Pierce is reduced by 15% | Ngọc Âm |
| **Untainted Heaven-Earth Zither (Thiên Địa Thanh Sắt)** | keystone | Cleanse 1 debuff every 3 pulses; +30% status resistance and +30% timer resistance | Attack is reduced by 15% | Tịnh Khúc |
| **Twenty-Five Strings Sever Discord (Nhị Thập Ngũ Huyền Đoạn Tạp)** | keystone | When you fire an art, strip 1 buff from the foe and apply 1 Slowed Time stack (once per 3 s); +20% soul resistance | Max health is reduced by 12% | Hợp Tấu |

## Rivalries & Synergies

- **Rival:** `duong_cam` (*Untainted Heaven-Earth Zither*) vs `kim_o` (*Purifying Noon-Sun Flame*) — serene musical cleansing vs blazing solar purification.
- **Synergies:** Pairs naturally with fast-casting arts builds, soul-defense setups, and timer-heavy matchups.

## World Trial

- **`ev_dao_trial_duong_cam`** (`on_tribulation_end` at `sect`, `mountain`, `ruin`): A twenty-five-string se zither resting in a stone pavilion after tribulation thunder fades. Offers Glimpse (`duong_cam`), Resonance (+1 tree point), Dao Slip (`duong_cam`), or a quiet departure.
