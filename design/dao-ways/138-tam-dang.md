# 138 · Tâm Đăng Đạo · *Tâm Đăng Trường Minh* (Way of the Soul-Lamp)

> **Category:** `heaven` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_tam_dang`
> **Road:** Tâm Đăng Lộ (`tam_ma_resist_pct` +2.0)
> **Theme stats:** `tam_ma_resist_pct`, `soul_res_pct`, `dao_tam`, `ward_efficiency_pct`, `healing_pct`, `health_regen_pct`, `than_thuc_pct`, `x_soul`

## Build directions

1. **Clutch Low-HP Lantern.** Survive lethal bursts with Lantern in the Dark's 35% HP ward-heal trigger and Eternal Heart-Lamp's down-refusal.
2. **Heart-Demon Clarity.** Stack tâm ma resistance, soul resistance, and periodic debuff cleansing to stay lucid under mental and curse pressure.
3. **Soul-Wick Retaliation.** Reflect incoming soul damage and ignite Ghost Fire on foes with Scorching Soul-Wick.

## Facets

### 1. Minh Đăng (Bright Inner Lamp)
- **Small:** `tam_ma_resist_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Tĩnh Hỏa (Steady Wick): `tam_ma_resist_pct` +2.5 · Đạo Tâm Minh (Lucid Heart): `dao_tam` +2.5 · Chiếu Hồn (Soul Lantern): `soul_res_pct` +2.0, `tam_ma_resist_pct` +1.5
- **Effects:**
  - **Major: Unquenchable Flame (Tâm Đăng Bất Diệt).** Gain +18% tâm ma resistance and +15% soul resistance; gain +20% healing while below 50% HP.
  - Minor: Steady Wick (Tĩnh Tâm Hỏa). +10% tâm ma resistance.
  - Minor: Clear Lantern (Minh Chiếu). +8% soul resistance.

### 2. Cứu Nạn (Clutch Lantern Ward)
- **Small:** `ward_efficiency_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Ấm Dầu (Warm Oil): `ward_efficiency_pct` +2.5 · Vi Quang (Gentle Glow): `healing_pct` +4.5, `health_regen_pct` +1.5 · Hộ Tâm Tráo (Lantern Ward): `ward_efficiency_pct` +2.0, `soul_res_pct` +2.5
- **Effects:**
  - **Major: Lantern in the Dark (Ám Dạ Cứu Đăng).** When dropping below 35% HP, ignite a Soul-Lamp ward equal to 22% max HP and heal 10% max HP (once per 18 s).
  - Minor: Lantern Shield (Đăng Tráo). +10% ward efficiency.
  - Minor: Merciful Glow (Từ Quang). +8% healing.

### 3. Tịnh Thần (Soul Clarity)
- **Small:** `than_thuc_pct` +2.0 · `dao_tam` +1.5
- **Stat notables:** Thanh Hỏa (Lucid Flame): `than_thuc_pct` +3.0 · An Thần (Calm Marrow): `health_regen_pct` +3.0 · Tịnh Hồn (Pure Soul): `soul_res_pct` +2.5, `dao_tam` +2.0
- **Effects:**
  - **Major: Purify the Heart-Demon (Tẩy Tịnh Tâm Ma).** Every 6 s, cleanse 1 debuff stack and restore 4% max linh lực.
  - Minor: Soul Clarity (Hồn Quang). +8% thần thức.
  - Minor: Quiet Restoration (An Dưỡng). +10% health regeneration.

### 4. Phản Chiếu (Lantern Radiance)
- **Small:** `x_soul` +1.5 · `dao_tam` +1.5
- **Stat notables:** Dư Hỏa (Ember Wick): `x_soul` +3.0 · Tàn Tinh (Lasting Spark): `ward_efficiency_pct` +3.0 · Đăng Ảnh (Lamp Reflection): `x_soul` +2.0, `than_thuc_pct` +2.0
- **Effects:**
  - **Major: Soul-Lamp Reckoning (Tâm Hỏa Phản Chiếu).** Deal +15% soul damage and reflect 15% of incoming soul damage.
  - Minor: Soul Ember (Hồn Hỏa). +10% soul damage.
  - Minor: Long-Burning Wick (Trường Đăng). +10% ward efficiency.

### 5. Truyền Đăng (Passing the Lamp)
- **Small:** `health_regen_pct` +2.0 · `tam_ma_resist_pct` +2.0
- **Stat notables:** Tục Hỏa (Relit Flame): `health_regen_pct` +3.0 · Quang Lộ (Bright Path): `healing_pct` +4.5, `dao_tam` +1.5 · Tâm Truyền (Heart Transmission): `dao_tam` +3.0
- **Effects:**
  - **Major: Kindle the Inner Wick (Truyền Đăng Tục Hỏa).** Every 5 s, restore 3% max HP and gain +10% healing taken for 3 s.
  - Minor: Night Watch (Thủ Dạ). During seclusion, the inner lamp wards off heart demons (+12% tâm ma resistance).
  - Minor: Warm Radiance (Hòa Quang). +10% healing.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Eternal Heart-Lamp (Vĩnh Minh Tâm Đăng)** | keystone | Once per fight, refuse going down at 1 HP, ignite a ward equal to 30% max HP, and gain status immunity for 2 s | Your max linh lực is reduced by 12% | Minh Đăng |
| **Beacon of Clarity (Thanh Tâm Chiếu Thế)** | keystone | While above 50% HP, gain +25% ward efficiency; while below 50% HP, gain +35% healing | Your direct physical attack is reduced by 15% | Cứu Nạn |
| **Scorching Soul-Wick (Phần Tâm Đăng Hỏa)** | keystone | Your soul hits apply 1 Ghost Fire stack (once per 1.5 s) and deal +20% more damage | Your body shield capacity is reduced by 20% | Phản Chiếu |

## Rivalries & Synergies

- **Rival:** `tue_nguyet` (*Frozen Moment*) — unquenchable inner light refusing defeat vs stagnant temporal lock.
- **Synergies:** Pairs naturally with soul-arts, ward-shield casters, and tribulation/seclusion-focused cultivators.

## World Trial

- **`ev_dao_trial_tam_dang`** (`on_tribulation_end` at `shrine`, `sect`, `ruin`): A wickless bronze oil lamp burning steadily in a dim shrine, driving away distractions. Offers Glimpse (`tam_dang`), Resonance (+1 tree point), Dao Slip (`tam_dang`), or quiet departure.
