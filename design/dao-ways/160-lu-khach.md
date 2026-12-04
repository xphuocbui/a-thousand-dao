# 160 · Lữ Khách Đạo · *Vạn Lý Độc Hành* (Way of the Wandering Traveler)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_lu_khach`
> **Road:** Vạn Lý Lộ (`travel_speed_pct` +2.0)
> **Theme stats:** `travel_speed_pct`, `escape_pct`, `evade_pct`, `basic_speed_pct`, `art_speed_pct`, `status_resist_pct`, `timer_resist_pct`, `linh_luc_regen_pct`

## Build directions

1. **Instant Disengagement.** Combine escape chance bonuses with `Weightless Departure` for guaranteed instant escapes and high opening evasion.
2. **Wind-Step Tempo.** Convert opening haste and evade triggers into stacking art speed and Wind buff momentum.
3. **Weathered Endurance.** Stack timer resistance, status resistance, and steady linh lực regeneration for long expeditions.

## Facets

### 1. Khinh Hành (Brisk Stride)
- **Small:** `travel_speed_pct` +1.5 · `basic_speed_pct` +1.5
- **Stat notables:** Bước Nhẹ (Light Step): `travel_speed_pct` +2.5 · Nhanh Chân (Fleet Foot): `basic_speed_pct` +2.5 · Gió Theo Gót (Wind at Heel): `travel_speed_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Light-Body Stride (Khinh Thân Hành Bộ).** Gain +12% basic speed and +8% evade during the first 10 s of battle.
  - Minor: Tireless Stride (Đường Dài Không Mỏi). +12% travel speed.
  - Minor: Nimble Footwork (Bộ Pháp Linh Hoạt). +6% evade.

### 2. Thoát Thân (Slipping Away)
- **Small:** `escape_pct` +1.5 · `evade_pct` +1.5
- **Stat notables:** Rút Lui Đúng Lúc (Timely Retreat): `escape_pct` +2.5 · Lách Mình (Slip the Grip): `evade_pct` +2.5 · Đổi Hướng (Sudden Pivot): `escape_pct` +1.5, `timer_resist_pct` +1.5
- **Effects:**
  - **Major: Cicada Sheds Its Shell (Kim Thiền Thoát Xác).** +25% escape chance; when you evade an attack, gain +12% evade for 3 s (once per 4 s).
  - Minor: Hidden Shortcut (Lối Tắt). +12% escape chance.
  - Minor: Dodge the First Blow (Tránh Đòn Đầu). +15% evade for the first 4 s of battle.

### 3. Tiên Phong (Trailblazer Momentum)
- **Small:** `art_speed_pct` +1.5 · `basic_speed_pct` +1.0
- **Stat notables:** Khởi Hành Sớm (Early Departure): `art_speed_pct` +2.5 · Đón Gió Mới (Meet the Wind): `basic_speed_pct` +2.0, `art_speed_pct` +1.0 · Nhanh Một Nhịp (One Beat Ahead): `evade_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: First Step Momentum (Tiên Thanh Đoạt Nhân).** At fight start, gain +20% opening haste for 5 s and +1 Wind buff stack.
  - Minor: First Gust (Gió Đầu Mùa). +8% art speed.
  - Minor: Catch the Beat (Chớp Nhịp). +10% basic speed for 5 s after fight start.

### 4. Phong Trần (Wind and Dust)
- **Small:** `status_resist_pct` +1.5 · `timer_resist_pct` +1.5
- **Stat notables:** Quen Gió Sương (Weathered by Frost): `status_resist_pct` +2.5 · Không Ngại Đường Xa (Unbound by Distance): `timer_resist_pct` +2.5 · Áo Tơi Chắn Bụi (Traveler Cloak): `status_resist_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Unstained by the Road (Phong Trần Bất Nhiễm).** +15% status resistance and +15% timer resistance.
  - Minor: Dew-Toughened (Dầm Sương). +10% status resistance.
  - Minor: Shake the Dust (Cởi Trói). +10% timer resistance.

### 5. Vạn Lý (Ten Thousand Miles)
- **Small:** `linh_luc_regen_pct` +1.5 · `travel_speed_pct` +1.5
- **Stat notables:** Hơi Thở Đường Dài (Long-Road Breath): `linh_luc_regen_pct` +2.5 · Chân Trời Rộng (Wide Horizon): `travel_speed_pct` +2.0, `escape_pct` +1.5 · Nhìn Xa (Far Sight): `linh_luc_regen_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Ten-Thousand-Mile Pace (Vạn Lý Trường Hành).** Every 4 s, restore 2.5% max linh lực and gain +6% art speed for 3 s.
  - Minor: Pace the Breath (Giữ Sức). +10% linh lực regeneration.
  - Minor: Wayside Rest (Quán Trọ Ven Đường). +10% travel speed and +8% mission income.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Weightless Departure (Khinh Thân Vô Ảnh)** | keystone | Escape attempts succeed instantly and you gain +25% evade for the first 8 s of battle | Cannot gain block rating bonuses above +10 | Thoát Thân |
| **Treading Snow Without Trace (Đạp Tuyết Vô Ngân)** | keystone | Gain +35% opening haste for 6 s; each time you evade, gain +10% art speed for 3 s (stacks up to 3 times) | Your max health is reduced by 10% | Tiên Phong |
| **Unwearied by Wind and Dust (Phong Trần Bất Quyến)** | keystone | Gain +25% timer resistance, +20% status resistance, and +12% linh lực regeneration | Your damage dampening is reduced by 8% | Phong Trần |

## Rivalries & Synergies

- **Rival:** `lu_khach` (*Weightless Departure*) vs `an_tinh` (*Idle Cloud, Wild Crane*) — restless wandering across ten thousand miles vs settled ease beneath an ancient pine.
- **Synergies:** Excels with Wind-element arts, evasion-counter builds, and map-roaming expedition playstyles.

## World Trial

- **`ev_dao_trial_lu_khach`** (`on_arrive` at `mountain`, `forest`, `town`): An old Ten-Thousand-Mile milestone with worn straw sandals humming with light qi. Offers Glimpse (`lu_khach`), Resonance (+1 tree point), Dao Slip (`lu_khach`), or a quiet departure.
