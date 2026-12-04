# 139 · Hành Lộ Đạo · *Vạn Lý Hành Giả* (Way of the Long Pilgrimage)

> **Category:** `heaven` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_hanh_lo`
> **Road:** Hành Lộ Lộ (`travel_speed_pct` +2.0)
> **Theme stats:** `travel_speed_pct`, `escape_pct`, `khi_huyet_pct`, `health_regen_pct`, `linh_luc_regen_pct`, `evade_pct`, `basic_speed_pct`, `co_duyen_pct`

## Build directions

1. **Late-Fight Pilgrim Stamina.** Outlast burst openers and trigger Second Wind on the Road + Unbreakable Pilgrim after 10–12 s in combat.
2. **Accumulating Stride & Momentum.** Build Stride and Journey stacks every few seconds to scale evade, basic speed, art speed, attack, and defense.
3. **World Mobility & Providence.** Accelerate regional travel, escape rates, and auspicious road encounters.

## Facets

### 1. Bước Dài (Long Stride)
- **Small:** `travel_speed_pct` +1.5 · `evade_pct` +1.5
- **Stat notables:** Khinh Lý (Light Sandals): `evade_pct` +2.5 · Tật Bộ (Swift Pace): `basic_speed_pct` +2.5 · Viễn Hành (Far Stride): `travel_speed_pct` +2.5
- **Effects:**
  - **Major: Pilgrim's Stride (Thiên Lý Hành Bộ).** Gain +10% evade; every 5 s in combat, gain 1 Stride stack (max 5, +4% evade and +4% basic speed per stack).
  - Minor: Straw Sandals (Thảo Lý). +8% evade.
  - Minor: Brisk Step (Khoái Bộ). +8% basic speed.

### 2. Bền Bỉ (Travel-Hardened Stamina)
- **Small:** `khi_huyet_pct` +1.5 · `health_regen_pct` +1.5
- **Stat notables:** Hành Lương (Road Rations): `khi_huyet_pct` +2.5 · Đều Hơi (Steady Breathing): `health_regen_pct` +2.5 · Trường Tức (Long Breath): `health_regen_pct` +1.5, `linh_luc_regen_pct` +1.5
- **Effects:**
  - **Major: Second Wind on the Road (Trường Đồ Dưỡng Khí).** After 12 s in combat, gain +25% health regeneration and +25% linh lực regeneration.
  - Minor: Stored Stamina (Tích Lương). +10% max khí huyết.
  - Minor: Catch Breath (Hồi Hơi). +12% health regeneration.

### 3. Thoát Thân (Road Escape)
- **Small:** `escape_pct` +1.5 · `linh_luc_regen_pct` +1.5
- **Stat notables:** Khoáng Dã (Open Horizon): `escape_pct` +2.5 · Thuận Phong (Wind at Back): `linh_luc_regen_pct` +2.5 · Khinh Thân (Light Body): `escape_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Dust on the Horizon (Trần Ai Thoát Tích).** Gain +20% escape; when below 40% HP, gain +18% evade and cleanse 1 debuff (once per 8 s).
  - Minor: Far Retreat (Viễn Độn). +12% escape.
  - Minor: Breeze Breath (Thanh Phong Tức). +10% linh lực regeneration.

### 4. Phong Trần (Wind & Dust)
- **Small:** `basic_speed_pct` +1.5 · `health_regen_pct` +1.5
- **Stat notables:** Phong Sương (Wind & Frost): `khi_huyet_pct` +2.5 · Thiết Đế (Iron Soles): `basic_speed_pct` +2.0, `evade_pct` +1.5 · Vạn Lý (Ten Thousand Miles): `travel_speed_pct` +2.5
- **Effects:**
  - **Major: Ten-Thousand-Mile Momentum (Vạn Lý Phong Trần).** Each pulse, gain 1 Journey stack (max 15): +1% attack and +1% defense per stack.
  - Minor: Trailblazer (Khai Lộ). During world travel, move faster across regions (+15% travel speed).
  - Minor: Frost-Hardened (Nhẫn Sương). +8% status resistance.

### 5. Cơ Duyên Đường (Road Providence)
- **Small:** `co_duyen_pct` +1.5 · `travel_speed_pct` +1.5
- **Stat notables:** Lữ Duyên (Wayfarer's Luck): `co_duyen_pct` +2.5 · Viễn Vọng (Clear Horizon): `travel_speed_pct` +1.5, `linh_luc_regen_pct` +1.5 · Phúc Tinh (Guiding Star): `co_duyen_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Pilgrim's Fortune (Hành Giả Cơ Duyên).** At fight start, gain +12% evade for 5 s; every 6 s, restore 3% max linh lực.
  - Minor: Wayfarer's Encounter (Lữ Khách Duyên). On the road, encounter auspicious opportunities more often (+10% cơ duyên).
  - Minor: Clear Horizon (Minh Mục). +10% accuracy.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Endless Horizon Stride (Vô Tận Hành Lộ)** | keystone | Gain +8% basic speed and +8% art speed per 6 s in combat (up to 4 times) | Your block rating is reduced by 25% | Bước Dài |
| **Unbreakable Pilgrim (Bất Quyện Hành Giả)** | keystone | After 10 s in combat, heal 4% max HP every 4 s and gain +20% status resistance | During the first 4 s of combat, your damage is reduced by 20% | Bền Bỉ |
| **Thousand-League Surge (Thiên Lý Bôn Tập)** | keystone | Every 3rd hit deals +25% bonus damage and grants +10% evade for 2 s | Your max shield capacity is reduced by 15% | Phong Trần |

## Rivalries & Synergies

- **Synergies:** Pairs naturally with travelling cultivators, late-scaling `tue_nguyet` builds, and hit-and-evade skirmishers.

## World Trial

- **`ev_dao_trial_hanh_lo`** (`on_arrive` at `wilds`, `mountain`, `city`): Deep ancient footprints pressed into blue stone stretching toward the horizon. Offers Glimpse (`hanh_lo`), Resonance (+1 tree point), Dao Slip (`hanh_lo`), or quiet departure.
