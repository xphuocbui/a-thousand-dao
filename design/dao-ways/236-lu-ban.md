# 236 · Cơ Quan Đạo · *Thiên Cơ Xuân Tỏa* (Way of Celestial Clockwork)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_lu_ban`
> **Road:** Cơ Quan Lộ (`defense_pct` +2.0)
> **Theme stats:** `art_speed_pct`, `defense_pct`, `block_rating`, `pierce_pct`, `refining_success`, `formation_power_pct`, `crit_damage_pct`, `attack_pct`

## Build directions

1. **Spring-Trap Counter.** Punish every enemy art with automatic counter-shots, Snared/Paralytic locks, and Leaking Ward + Qi Disruption.
2. **Qi-Overspend Backlash.** Burn enemy linh lực whenever foes overspend or fire arts, starving high-cost casters.
3. **Perpetual Automaton.** Stack defense, block rating, and Metal buffs while firing repeating mechanical bolts every few arts or pulses.

## Facets

### 1. Xuân Cơ (Spring-Trigger)
- **Small:** `attack_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Lò Xo Căng (Taut Spring): `attack_pct` +2.5 · Chốt Đồng (Brass Pin): `pierce_pct` +2.5 · Phản Kích Cơ (Snap Trigger): `attack_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Clockwork Snare (Xuân Cơ Phản Tỏa).** Whenever a foe fires an art, snap back with a counter hit (`c_trig` 0.45) and apply 1 Snared stack for 3 s (once per 2.5 s).
  - Minor: Coiled Spring (Lò Xo Cuộn). +10% attack.
  - Minor: Brass Pin Tip (Chốt Nhọn). +10% pierce.

### 2. Bánh Răng (Gearwork Rhythm)
- **Small:** `art_speed_pct` +1.5 · `crit_damage_pct` +2.0
- **Stat notables:** Khớp Nhịp (Gear Cadence): `art_speed_pct` +2.5 · Răng Thép (Steel Tooth): `crit_damage_pct` +3.0 · Chuyển Trục (Axle Turn): `art_speed_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Escapement Gear (Cơ Luân Vận Chuyển).** Every 3 pulses, gain 1 Metal buff stack and +12% art speed for 4 s.
  - Minor: Oiled Cog (Bánh Răng Trơn). +10% art speed.
  - Minor: Ratchet Tooth (Móc Răng Cưa). +12% crit damage.

### 3. Bẫy Ngầm (Hidden Trap)
- **Small:** `defense_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Vỏ Sắt (Iron Casing): `defense_pct` +2.5 · Dây Căng (Tripwire): `pierce_pct` +2.5 · Khóa Ngầm (Hidden Latch): `block_rating` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Overwind Backlash (Cơ Quan Phản Phệ).** Whenever a foe pays extra cost or fires an art, burn 5% of their current linh lực and deal counter damage (once per 3 s).
  - Minor: Tension Wire (Dây Căng Ngầm). +12% defense.
  - Minor: Hair-Trigger (Cò Nhạy). +10% accuracy.

### 4. Thiên Công (Celestial Craft)
- **Small:** `defense_pct` +1.5 · `block_rating` +1.5
- **Stat notables:** Thiết Giáp (Automaton Plate): `defense_pct` +2.5 · Thuẫn Cơ (Clockwork Buckler): `block_rating` +2.5 · Kỹ Nghệ (Fine Joinery): `art_speed_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Automaton Bulwark (Khôi Lỗi Hộ Thành).** At fight start, gain a 14% max health shield and +15% block rating for 8 s.
  - Minor: Master Joinery (Khớp Mộng Tinh Xảo). +12% refining success.
  - Minor: Blueprint Precision (Đồ Bản Chuẩn Xác). +12% formation power.

### 5. Liên Hoàn (Repeating Mechanism)
- **Small:** `block_rating` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Trục Cân (Balanced Axle): `block_rating` +2.5 · Nỏ Liên Châu (Repeating Bolt): `art_speed_pct` +2.0, `attack_pct` +1.0 · Khoá Thép (Steel Ratchet): `defense_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Repeating Crossbow Rack (Liên Hoàn Nỏ Giá).** Every 2 arts you fire, loose a free mechanical bolt (`c_trig` 0.40, once per 2 s).
  - Minor: Balanced Axle (Trục Cân Bằng). +10% block rating.
  - Minor: Steel Ratchet (Khấc Thép). +10% all resistances.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Heaven-Earth Spring-Trap (Thiên Địa Xuân Cơ Tỏa)** | keystone | Whenever a foe fires an art, fire a heavy counter (`c_trig` 0.65) and apply 1 Paralytic stack for 2 s (once per 2 s) | Evade is reduced by 15% | Xuân Cơ |
| **Qi-Overspend Detonator (Khí Tỏa Phản Bạo)** | keystone | Whenever a foe fires an art, apply 1 Leaking Ward stack and 1 Qi Disruption stack (once per 2.5 s); +20% pierce | Healing received is reduced by 12% | Bẫy Ngầm |
| **Perpetual Celestial Automaton (Vĩnh Động Thiên Cơ)** | keystone | +20% art speed and +25% defense; every 4 pulses trigger a free mechanical bolt (`c_trig` 0.35) | Basic speed is reduced by 15% | Liên Hoàn |

## Rivalries & Synergies

- **Rival:** `lu_ban` (*Qi-Overspend Detonator*) vs `van_chu` (*One Word Shatters Falsehood*) — reactive clockwork traps vs proactive scholarly silence.
- **Synergies:** Pairs with refining/formation crafters and Metal-buff or block-tank arts setups.

## World Trial

- **`ev_dao_trial_lu_ban`** (`on_fight_end` at `ruin`, `sect`, `secret_realm`): A three-tiered bronze coffer packed with interlocking gears and coiled springs. Offers Glimpse (`lu_ban`), Resonance (+1 tree point), Dao Slip (`lu_ban`), or a quiet departure.
