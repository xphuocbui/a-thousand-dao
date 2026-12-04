# 237 · Pháo Hỏa Đạo · *Tinh Hỏa Loạn Tráo* (Way of Starfire Pyrotechnics)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_phung_hoa`
> **Road:** Pháo Hỏa Lộ (`crit_chance_pct` +2.0)
> **Theme stats:** `art_speed_pct`, `crit_chance_pct`, `crit_damage_pct`, `element_affinity_pct`, `attack_pct`, `accuracy_pct`, `resist_pen_pct`, `stack_effect_pct`

## Build directions

1. **Blinding Spark Detonation.** Apply Blinded at fight start, on every 2nd art, and on critical strikes, dealing +25% damage to Blinded foes.
2. **Timed Fuse Barrage.** Plant 1.5–2.0 s fuse timers on every art cast that detonate into free flash hits and Fire debuffs.
3. **Starfire Supernova.** Push crit chance and crit damage to extremes at the cost of higher art linh lực expenditure.

## Facets

### 1. Hỏa Tinh (Festival Sparks)
- **Small:** `crit_chance_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Tia Lửa (Spark Flash): `crit_chance_pct` +2.0 · Ngòi Sáng (Bright Fuse): `art_speed_pct` +2.5 · Hoa Đăng (Lantern Spark): `crit_chance_pct` +1.0, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Dazzling Spark (Hoa Tinh Đoạt Nhãn).** Every 2 arts you fire, apply 1 Blinded stack to the foe for 3 s and gain +12% crit chance for 4 s (once per 2 s).
  - Minor: Powder Grain (Hạt Thuốc Súng). +6% crit chance.
  - Minor: Bright Fuse (Ngòi Cháy Nhanh). +10% art speed.

### 2. Nổ Phát (Flash Detonation)
- **Small:** `crit_damage_pct` +2.0 · `stack_effect_pct` +1.5
- **Stat notables:** Chớp Nổ (Flash Burst): `crit_damage_pct` +3.0 · Tàn Hồng (Crimson Ash): `stack_effect_pct` +2.5 · Hỏa Lôi (Firecracker Core): `attack_pct` +1.5, `crit_damage_pct` +2.0
- **Effects:**
  - **Major: Sky-Lantern Burst (Thiên Đăng Bạo Phát).** When you land a critical strike, deal +20% damage and apply 1 Fire debuff stack to the foe (once per 1.5 s).
  - Minor: Flashbang Core (Nhân Bạo Quang). +15% crit damage.
  - Minor: Crackling Ember (Than Nổ Lách Tách). +12% stack effect.

### 3. Dẫn Ngòi (Fuse Timing)
- **Small:** `element_affinity_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Ngòi Nhanh (Quick Fuse): `element_affinity_pct` +2.5 · Xuyên Màn (Pierce Screen): `resist_pen_pct` +2.5 · Hỏa Dẫn (Flame Lead): `art_speed_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Delayed Star-Shell (Hoãn Ngòi Tinh Pháo).** When you fire an art, plant a 2 s fuse timer that detonates for a free flash hit (`c_trig` 0.45, once per 3 s).
  - Minor: Quick Fuse (Dẫn Ngòi Nhạy). +10% stack duration.
  - Minor: Scorched Trail (Vệt Khói Cháy). +10% resistance penetration.

### 4. Quang Màn (Blinding Curtain)
- **Small:** `accuracy_pct` +1.5 · `crit_chance_pct` +1.0
- **Stat notables:** Chuẩn Xác (Keen Aim): `accuracy_pct` +2.5 · Màn Sáng (Glare Veil): `crit_chance_pct` +1.5, `art_speed_pct` +1.5 · Khói Hội (Festival Haze): `accuracy_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Festival Smoke Screen (Khói Hoa Loạn Nhãn).** At fight start, apply 1 Blinded stack to the foe and gain +15% evade for 6 s.
  - Minor: Glare Veil (Màn Chói Mắt). +6% evade.
  - Minor: Sharp Sight (Mắt Tinh). +10% accuracy.

### 5. Tinh Hỏa (Starfire Crown)
- **Small:** `attack_pct` +1.5 · `crit_damage_pct` +2.0
- **Stat notables:** Hồng Pháo (Crimson Shell): `attack_pct` +2.5 · Liên Châu (Salvo): `crit_damage_pct` +2.5, `crit_chance_pct` +1.0 · Tinh Quang (Starlight): `element_affinity_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Thousand-Spark Salvo (Thiên Tinh Loạn Vũ).** Every 4 hits you land grant +15% attack and +15% crit damage for 4 s.
  - Minor: Crimson Powder (Thuốc Pháo Đỏ). +10% attack.
  - Minor: Festive Craft (Nghệ Pháo Lễ Hội). +10% talisman power.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ten-Thousand-Lantern Flash (Vạn Đăng Đoạt Quang)** | keystone | Deal +25% damage to Blinded foes; your critical hits apply 1 Blinded stack (once per 2 s) | Defense is reduced by 15% | Hỏa Tinh |
| **Crimson Starfire Supernova (Xích Tinh Siêu Bạo)** | keystone | +25% crit chance and +35% crit damage | Art linh lực cost is increased by 15% | Nổ Phát |
| **Chain-Fuse Sky Barrage (Liên Ngòi Phá Thiên)** | keystone | Every art triggers a 1.5 s fuse detonation (`c_trig` 0.55, once per 2 s) and applies 1 Fire debuff stack | Max health is reduced by 12% | Dẫn Ngòi |

## Rivalries & Synergies

- **Rival:** `phung_hoa` (*Ten-Thousand-Lantern Flash*) vs `linh_vuu` (*Thousand-Peak Echoing Palm*) — blinding pyrotechnic bursts vs agile physical follow-ups.
- **Synergies:** Synergizes with Fire/crit Daos (`kim_o`), talisman crafters, and linh lực sustain (`ngoc_tho`).

## World Trial

- **`ev_dao_trial_phung_hoa`** (`on_arrive` at `market`, `sect`, `valley`): An old lantern-maker's shed holding crimson paper tubes and glinting starfire powder. Offers Glimpse (`phung_hoa`), Resonance (+1 tree point), Dao Slip (`phung_hoa`), or a quiet departure.
