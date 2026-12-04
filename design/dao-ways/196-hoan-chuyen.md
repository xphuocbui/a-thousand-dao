# 196 · Hoán Chuyển Đạo · *Cửu Chuyển Sinh Tức* (Way of Nine Revolutions)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_hoan_chuyen`
> **Road:** Cửu Chuyển Lộ (`khi_huyet_pct` +2.0)
> **Theme stats:** `khi_huyet_pct`, `healing_pct`, `healing_taken_pct`, `health_regen_pct`, `linh_luc_regen_pct`, `lifespan_pct`, `defense_pct`, `cultivation_speed_pct`

## Build directions

1. **Nine-Turn Cycle Engine.** Build Revolution stacks every 2 pulses (accelerated when hit below 50% HP) to trigger full-cycle heals, qi restoration, and debuff cleansing.
2. **Ascent Scaling.** Accumulate up to 3 Ascent stacks per completed cycle for +18% max health and +18% damage dealt, unlocking an extra revive.
3. **Overheal Ward Conversion.** Turn excess healing into protective ward shields via *Marrow-Reforging Tide*.

## Facets

### 1. Nhất Chuyển (First Turn)
- **Small:** `khi_huyet_pct` +1.5 · `health_regen_pct` +1.0
- **Stat notables:** Khởi Chuyển (Begin the Turn): `khi_huyet_pct` +2.5 · Sinh Huyết (Kindle Blood): `health_regen_pct` +2.5 · Cố Bản (Anchor Vitality): `defense_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: First-Turn Vitality (Khởi Chuyển Sinh Cơ).** Every 2 pulses, gain 1 Revolution stack (cap 9); each stack grants +2% healing and +2% defense.
  - Minor: Surging Lifeblood (Huyết Thịnh). +8% max health.
  - Minor: Circulating Warmth (Mạch Ấm). +12% health regeneration.

### 2. Tuần Hoàn (Great Cycle)
- **Small:** `healing_pct` +1.5 · `linh_luc_regen_pct` +1.0
- **Stat notables:** Chuyển Khí (Circulate Qi): `linh_luc_regen_pct` +2.5 · Hồi Sinh (Gentle Renewal): `healing_pct` +2.5 · Vòng Tròn (Unbroken Ring): `healing_pct` +1.5, `health_regen_pct` +1.5
- **Effects:**
  - **Major: Cyclical Restoration (Tuần Hoàn Hồi Nguyên).** When you reach 9 Revolution stacks, consume them to heal 14% max health and restore 12% max linh lực.
  - Minor: Sustained Breath (Tiếp Tức). +10% linh lực regeneration.
  - Minor: Nourished Frame (Thụ Dưỡng). +10% healing received.

### 3. Thoát Thai (Shedding the Husk)
- **Small:** `healing_taken_pct` +1.5 · `defense_pct` +1.0
- **Stat notables:** Lột Xác (Shed the Old): `healing_taken_pct` +2.5 · Thanh Trọc (Purge Impurity): `defense_pct` +2.5 · Tân Sinh (Fresh Marrow): `khi_huyet_pct` +1.5, `lifespan_pct` +1.5
- **Effects:**
  - **Major: Shedding the Husk (Thoát Thai Hoán Cốt).** When you complete a 9-Revolution cycle, cleanse 2 debuff stacks and gain +12% attack for 6 s.
  - Minor: Preserve Years (Dưỡng Thọ). +8% lifespan.
  - Minor: Cycle Tempering (Luyện Thân). During seclusion, cyclical breathing grants +8% cultivation speed.

### 4. Hoán Cốt (Reforging the Marrow)
- **Small:** `defense_pct` +1.5 · `khi_huyet_pct` +1.0
- **Stat notables:** Cốt Ngọc (Jade Marrow): `defense_pct` +2.5 · Kiên Cốt (Tempered Bone): `khi_huyet_pct` +2.5 · Tái Tạo (Reforged Frame): `healing_taken_pct` +1.5, `health_regen_pct` +1.5
- **Effects:**
  - **Major: Marrow-Reforging Pulse (Hoán Cốt Phục Sinh).** When you are hit below 50% health, immediately gain 2 Revolution stacks and heal 4% max health (once per 4 s).
  - Minor: Enduring Body (Thân Bền). +8% defense.
  - Minor: Absorb Elixir (Hấp Thu Linh Dược). +10% pill effectiveness.

### 5. Cửu Chuyển (Ninth Revolution)
- **Small:** `healing_pct` +1.5 · `lifespan_pct` +1.0
- **Stat notables:** Cửu Biến (Ninefold Turn): `healing_pct` +2.5 · Trường Sinh (Long Vitality): `lifespan_pct` +2.5 · Bất Tức (Ceaseless Cycle): `health_regen_pct` +1.5, `linh_luc_regen_pct` +1.5
- **Effects:**
  - **Major: Ninth-Revolution Ascent (Cửu Chuyển Thăng Hoa).** Each completed 9-Revolution cycle grants 1 Ascent stack (cap 3); each stack gives +6% max health and +6% damage dealt.
  - Minor: Returning Tide (Hồi Lưu). +10% healing power.
  - Minor: Nurture Herbs (Dưỡng Dược). In herb fields, vital cycles nourish roots (+10% herb growth).

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Nine-Turn Immortal Cycle (Cửu Chuyển Hoàn Nguyên)** | keystone | Revolution cycles complete at 6 stacks instead of 9, and each cycle restores 12% max health and grants a 10% max health ward | Your burst damage on single hits is reduced by 12% | Tuần Hoàn |
| **Marrow-Reforging Tide (Hoán Cốt Triều Sinh)** | keystone | Whenever you heal, 35% of overhealing converts into a ward shield (up to 25% max health) | Your evasion is reduced by 15% | Hoán Cốt |
| **Unbroken Wheel of Renewal (Sinh Tức Bất Tuyệt)** | keystone | Once per fight, if you would be downed after completing at least 1 cycle, revive with 30% max health and 20% max linh lực | Your opening art speed during the first 6 s is reduced by 15% | Cửu Chuyển |

## Rivalries & Synergies

- **Rival:** `hoan_chuyen` (*Nine-Turn Immortal Cycle*) vs `bien_huyen` (*Kaleidoscope of Nine Mists*) — grounded vital cycles against shifting mist illusions.
- **Synergies:** Pairs naturally with `nguyen_vong` and ward-healing builds that thrive in extended encounters.

## World Trial

- **`ev_dao_trial_hoan_chuyen`** (`on_breakthrough` at `herb_valley`, `sect`, `mountain`): A nine-bend stream winding around an ancient tree that sheds and regrows its leaves in a single watch. Offers Glimpse (`hoan_chuyen`), Resonance (+1 tree point), Dao Slip (`hoan_chuyen`), or a quiet departure.
