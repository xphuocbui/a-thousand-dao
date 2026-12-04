# 247 · Bát Quái Đạo · *Tiên Thiên Bát Quái* (Way of the Eight Trigrams)

> **Category:** `heaven` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_bat_quai`
> **Road:** Bát Quái Lộ (`element_affinity_pct` +2.0)
> **Theme stats:** `element_affinity_pct`, `attack_pct`, `evade_pct`, `ward_efficiency_pct`, `cast_ward_duration_pct`, `art_speed_pct`, `resist_pct`, `dao_tam`

## Build directions

1. **Eight-Trigram Wheel.** Advance the Trigram Wheel with each art fired, weaving between +12% evade windows and releasing a counter strike at 8 steps.
2. **Heaven-Earth Ward & Cleave.** Pair every 4th art's Heaven-Trigram Cleave (+24% damage, +12% armor penetration) with Earth-Mountain Trigram Ward shields and buff strips.
3. **Thunder-Fire Crit Tempo.** Trigger Thunder-Fire Trigram Surge on crits for +15% art speed and +10% critical damage while sustaining linh lực via Water-Wind evades.

## Facets

### 1. Càn Trạch (Heaven & Lake)
- **Small:** `attack_pct` +1.5 · `element_affinity_pct` +1.0
- **Stat notables:** Thiên Hành Kiện (Tireless Heaven): `attack_pct` +2.5 · Đoài Trạch Nhu (Lake-Mirror Edge): `element_affinity_pct` +2.5 · Càn Đoài Tương Ứng (Heaven-Lake Accord): `attack_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Heaven-Trigram Cleave (Càn Thiên Trảm).** Every 4th art fired invokes the Heaven Trigram, dealing +24% damage and granting +12% armor penetration for that art.
  - Minor: Yang Heaven Force (Càn Dương Lực). +10% attack.
  - Minor: Clear Lake Intent (Trạch Minh Ý). +10% elemental affinity.

### 2. Ly Chấn (Fire & Thunder)
- **Small:** `art_speed_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Chấn Lôi Động (Stirring Thunder): `art_speed_pct` +2.5 · Ly Hỏa Minh (Radiant Flame): `element_affinity_pct` +2.5 · Lôi Hỏa Tương Bác (Thunder-Fire Clash): `attack_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Thunder-Fire Trigram Surge (Ly Chấn Kinh Lôi).** When you land a critical hit, enter Thunder-Fire Trigram for 4 s (+15% art speed and +10% critical damage, once per 3 s).
  - Minor: Swift Thunder (Tật Chấn). +8% art speed.
  - Minor: Illuminating Flame (Hỏa Chiếu). Your arts have +8% critical chance.

### 3. Khảm Tốn (Water & Wind)
- **Small:** `evade_pct` +1.5 · `art_speed_pct` +1.0
- **Stat notables:** Tốn Phong Hành (Wind-Gale Step): `evade_pct` +2.5 · Khảm Thủy Lưu (Deep Water Flow): `resist_pct` +2.5 · Phong Thủy Tương Tùy (Wind-Water Drift): `evade_pct` +1.5, `element_affinity_pct` +1.5
- **Effects:**
  - **Major: Water-Wind Trigram Shift (Khảm Tốn Lưu Phong).** When you evade an attack, restore 2% max linh lực and gain +10% evade for 3 s (once per 1.5 s).
  - Minor: Wind Agility (Phong Tấn). +6% evade.
  - Minor: Nourishing Current (Thủy Nhuận). +10% linh lực regeneration.

### 4. Khôn Cấn (Earth & Mountain)
- **Small:** `ward_efficiency_pct` +1.5 · `resist_pct` +1.0
- **Stat notables:** Cấn Sơn Chỉ (Still Mountain): `ward_efficiency_pct` +2.5 · Khôn Hậu Tải (Thick Earth): `resist_pct` +2.5 · Sơn Địa Tĩnh Thủ (Mountain-Earth Guard): `cast_ward_duration_pct` +2.0, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Earth-Mountain Trigram Ward (Khôn Cấn Hộ Trận).** When you take a hit while your ward is active, gain a shield equal to 6% max health and +12% all resistance for 3 s (once per 3 s).
  - Minor: Mountain Stillness (Cấn Tĩnh). +12% ward efficiency.
  - Minor: Broad Earth (Khôn Hậu). +8% all resistance.

### 5. Luân Quái (Trigram Rotation)
- **Small:** `element_affinity_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Bát Phương Dịch (Eight-Direction Shift): `element_affinity_pct` +2.5 · Định Quái Tâm (Diviner's Poise): `dao_tam` +2.5 · Chu Lưu Bất Tức (Ceaseless Cycle): `evade_pct` +1.5, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Eight-Trigram Wheel (Bát Quái Luân Chuyển).** Each art fired advances the Trigram Wheel (cap 8); every 2nd step grants +12% evade for 2.5 s, and at 8 steps release a counter strike (`c_trig` 0.55) and reset.
  - Minor: Turn the Trigram (Chuyển Quái). +10% cast ward duration.
  - Minor: Trigram Omen (Chiêm Quái). Gain +10% encounter luck during world events.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Eight-Trigram Grand Cycle (Bát Quái Chu Thiên)** | keystone | While the Trigram Wheel has 4+ steps, gain +14% attack, +10% evade, and +12% ward efficiency | At 0–1 wheel steps, your art speed is reduced by 10% | Luân Quái |
| **Primordial Heaven-Earth Inversion (Tiên Thiên Càn Khôn)** | keystone | Every 4th art also triggers a 4% max health ward shield and strips 1 buff stack from the foe | Your critical damage is reduced by 15% | Càn Trạch |
| **Eight-Gate Formation Lock (Bát Môn Định Trận)** | keystone | Whenever a ward absorbs damage, fire a counter pulse (`c_trig` 0.45, once per 1.5 s) and gain +8% elemental affinity for 4 s | Your evade is reduced by 8% | Khôn Cấn |

## Rivalries & Synergies

- **Rival:** `tuong_so` (*Number of the Great Expansion*) vs `bat_quai` (*Eight-Trigram Grand Cycle*) — cyclical trigram adaptation vs fixed cosmic numerology.
- **Synergies:** Pairs naturally with cast-ward, art-tempo, and multi-elemental builds.

## World Trial

- **`ev_dao_trial_bat_quai`** (`on_discover` at `ruin`, `sect`, `wild`): A self-turning eight-trigram stone dial in a ruined temple courtyard. Offers Glimpse (`bat_quai`), Resonance (+1 tree point), Dao Slip (`bat_quai`), or a quiet departure.
