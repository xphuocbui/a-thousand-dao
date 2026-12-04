# 115 · Kiến Đạo · *Định Trụ Lập Cương* (Way of Sacred Architecture)

> **Category:** `craft` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_kien_abode`
> **Road:** Định Trụ Lộ (`formation_power_pct` +2.0)
> **Theme stats:** `formation_power_pct`, `formation_upkeep_pct`, `ward_efficiency_pct`, `cast_ward_duration_pct`, `defense_pct`, `body_shield_pct`, `resist_pct`, `status_resist_pct`

## Build directions

1. **Cornerstone Pillar.** Anchor your position with unmoved immunity and surge defense and all-resistance while holding any shield.
2. **Sanctuary Ward Dome.** Extend ward durations and efficiency while converting ward absorptions into Earth stacks and steady healing.
3. **Formation Geometry.** Scale cave-abode and combat formation power while lowering upkeep overhead.

## Facets

### 1. Lập Trụ (Cornerstone Pillar)
- **Small:** `defense_pct` +1.5 · `body_shield_pct` +1.5
- **Stat notables:** Đá Tảng (Cornerstone): `defense_pct` +2.5 · Trụ Đá (Stone Pillar): `body_shield_pct` +2.5 · Đặt Móng (Lay Foundation): `defense_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Cornerstone Pillar Anchor (Lập Trụ Bất Di).** You cannot be displaced; while holding a shield, gain +14% defense and +10% all resistance.
  - Minor: Abode Deep Footing (Móng Sâu). +10% defense.
  - Minor: Ashlar Wall (Tường Đá). +10% body shield.

### 2. Hộ Tráo (Sanctuary Ward)
- **Small:** `ward_efficiency_pct` +1.5 · `cast_ward_duration_pct` +1.5
- **Stat notables:** Mái Vòm (Vaulted Dome): `ward_efficiency_pct` +2.5 · Trường Tồn (Enduring Span): `cast_ward_duration_pct` +2.5 · Hộ Điện (Sanctum Ward): `ward_efficiency_pct` +1.5, `body_shield_pct` +1.5
- **Effects:**
  - **Major: Sanctuary Dome Ward (Thánh Điện Hộ Tráo).** At fight start and every 10 s, gain a 6% max-health ward shield for 6 s; cast wards last 20% longer.
  - Minor: Braced Rafters (Kèo Vững). +12% ward efficiency.
  - Minor: Load-Bearing Beam (Cột Chống). +12% cast ward duration.

### 3. Trận Cước (Formation Footing)
- **Small:** `formation_power_pct` +1.5 · `formation_upkeep_pct` +1.5
- **Stat notables:** Bố Cục (Sacred Layout): `formation_power_pct` +2.5 · Tiết Khí (Low Upkeep): `formation_upkeep_pct` +2.5 · Địa Mạch (Leyline Seat): `formation_power_pct` +1.5, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Leyline Formation Seat (Địa Mạch Trận Cước).** When your ward absorbs damage, gain 1 Earth buff stack and +8% all resistance for 4 s (once per 2 s).
  - Minor: Leyline Node (Tụ Linh Trận). +12% formation power.
  - Minor: Balanced Upkeep (Giảm Hao Trận). +12% formation upkeep efficiency.

### 4. Cửu Cung (Nine-Palace Harmony)
- **Small:** `resist_pct` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Cân Bằng (Symmetry): `resist_pct` +2.5 · Tĩnh Điện (Quiet Hall): `status_resist_pct` +2.5 · Bát Quái Đường (Octagon Hall): `resist_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Nine-Palace Balance (Cửu Cung Điều Hòa).** Every 6 s, cleanse 1 debuff and reduce incoming damage by 10% for 3 s.
  - Minor: Insulated Wall (Tường Kháng). +8% all resistance.
  - Minor: Sealed Threshold (Cửa Kín). +10% status resistance.

### 5. Kiến Trúc (Sacred Blueprint)
- **Small:** `formation_power_pct` +1.5 · `ward_efficiency_pct` +1.5
- **Stat notables:** Thước Chuẩn (Plumb Line): `formation_power_pct` +2.0, `status_resist_pct` +1.0 · Đồ Hình (Master Blueprint): `ward_efficiency_pct` +2.5 · Dựng Lầu (Raise the Pavilion): `defense_pct` +1.5, `cast_ward_duration_pct` +1.5
- **Effects:**
  - **Major: Pavilion Frame Guard (Cung Khuyết Hộ Thể).** When you fire an art, gain a 4% max-health shield for 4 s (once per 4 s).
  - Minor: Carpenter Square (Thước Mộc). Cave-abode formation power +12%.
  - Minor: Crossbeam (Xà Ngang). +10% shield efficiency.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Sky-Propping Pillar (Kình Thiên Cự Trụ)** | keystone | You cannot be displaced; while holding a shield, gain +18% defense and +15% all resistance | Your escape chance is reduced by 20% | Lập Trụ |
| **Nine-Palace Golden Sanctuary (Cửu Cung Kim Thành Tráo)** | keystone | Cast wards last 30% longer and shields are 30% stronger; when your ward absorbs damage, heal 1.5% max health (once per 2 s) | Your attack is reduced by 10% | Hộ Tráo |
| **Unshakeable Foundation (Bất Bại Căn Cơ)** | keystone | Every 5 s, gain a 4% max-health shield and cleanse 1 debuff | Your basic speed is reduced by 12% | Cửu Cung |

## Rivalries & Synergies

- **Rival:** `kien_abode` (*Nine-Palace Golden Sanctuary*) vs `nong` (*Golden Autumn Reap*) — static geometric sanctuary against cyclical seasonal growth.
- **Synergies:** Pairs naturally with formation-heavy and ward-centric builds.

## World Trial

- **`ev_dao_trial_kien_abode`** (`on_breakthrough` at `sect`, `ruin`, `mountain`): A nine-pillar bluestone pavilion standing unblemished amid cracked stone. Offers Glimpse (`kien_abode`), Resonance (+1 tree point), Dao Slip (`kien_abode`), or a quiet departure.
