# 252 · Cửu Tiêu Đạo · *Cửu Tiêu Lăng Phong* (Way of the Nine Empyreans)

> **Category:** `heaven` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_cuu_tieu`
> **Road:** Thanh Vân Lộ (`evade_pct` +2.0)
> **Theme stats:** `evade_pct`, `basic_speed_pct`, `attack_pct`, `crit_damage_pct`, `pierce_pct`, `travel_speed_pct`, `escape_pct`, `art_speed_pct`

## Build directions

1. **Sky Height Ascension.** Build Sky Height stacks via evades and arts to gain scaling evade, attack, basic speed, and art speed.
2. **Empyrean Thunder Plunge.** At 6 Sky Height stacks, unleash a devastating plunging strike (+35% damage, +20% pierce, Paralytic)—or retain half your stacks with *Falling Sky-Thunder Dive*.
3. **Wind Rider Opening.** Dominate the opening 5 s with *Ten-Thousand-Li Wind Rider* (+25% opening speed, +18% evade) and Sky-Treading Counter hits on evades.

## Facets

### 1. Thanh Vân (Azure Clouds)
- **Small:** `evade_pct` +1.5 · `art_speed_pct` +1.0
- **Stat notables:** Đạp Vân Bộ (Cloud-Treading Step): `evade_pct` +2.5 · Thanh Vân Khinh Thân (Light Cloud Body): `basic_speed_pct` +2.5 · Vân Cao Vô Ảnh (High-Cloud Veil): `evade_pct` +1.5, `escape_pct` +1.5
- **Effects:**
  - **Major: Azure Cloud Ascent (Thanh Vân Thăng Tiêu).** Each evade or art fired grants 1 Sky Height stack (cap 6, +3% evade and +3% attack per stack).
  - Minor: Weightless Cloud (Khinh Vân). +6% evade.
  - Minor: Cloud Trail (Vân Tung). +12% escape chance.

### 2. Thiên Phong (Celestial Gale)
- **Small:** `basic_speed_pct` +1.5 · `art_speed_pct` +1.0
- **Stat notables:** Cửu Thiên Cuồng Phong (High-Sky Gale): `basic_speed_pct` +2.5 · Tật Phong Quyết (Swift Gale Art): `art_speed_pct` +2.5 · Ngự Phong Nhi Hành (Wind-Riding Grace): `evade_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Celestial Gale Dash (Thiên Phong Tật Ảnh).** At 3+ Sky Height stacks, gain +15% basic attack speed and +12% art speed.
  - Minor: Gale Velocity (Phong Tốc). +10% basic attack speed.
  - Minor: Sky Horizon (Thiên Nhai). +12% travel speed on the world map.

### 3. Cửu Thiên Lôi (Empyrean Thunder)
- **Small:** `attack_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Thiên Lôi Chấn (Sky-Thunder Crack): `attack_pct` +2.5 · Lôi Kích Xuyên Không (Sky-Splitting Bolt): `pierce_pct` +2.5 · Cửu Tiêu Chấn Động (Empyrean Shock): `attack_pct` +1.5, `crit_damage_pct` +2.0
- **Effects:**
  - **Major: Empyrean Thunder Plunge (Cửu Thiên Lôi Trụy).** At 6 Sky Height stacks, your next hit consumes all stacks to deal +35% damage, +20% pierce, and apply 1 Paralytic stack for 2.5 s.
  - Minor: Thunder Peal (Lôi Minh). +10% attack.
  - Minor: Cloud-Piercer (Xuyên Vân). +10% pierce.

### 4. Lăng Không (Sky-Treading)
- **Small:** `evade_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Lăng Hư Bộ (Void-Treading Step): `evade_pct` +2.5 · Phản Kích Không Trung (Mid-Air Counter): `attack_pct` +2.5 · Cao Không Vô Địch (Skyline Poise): `evade_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Sky-Treading Counter (Lăng Không Phản Kích).** When you evade an attack while holding 2+ Sky Height stacks, immediately launch a plunging counter hit (`c_trig` 0.45, once per 1.2 s).
  - Minor: Step on Air (Đảo Hư). +8% art speed.
  - Minor: Ride the Updraft (Thừa Phong). Start combat with 2 Sky Height stacks.

### 5. Phi Thăng (Ascendant Plunge)
- **Small:** `crit_damage_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Trực Thượng Cửu Tiêu (Straight to the Ninth Sky): `crit_damage_pct` +3.0 · Thiên Ngoại Trọng Kích (Meteor Dive): `pierce_pct` +2.5 · Phi Long Tại Thiên (Soaring Sky Dragon): `attack_pct` +1.5, `crit_damage_pct` +2.0
- **Effects:**
  - **Major: Ascendant Sky-Dive (Phi Thăng Trọng Lạc).** Your plunging hits and arts fired at 4+ Sky Height stacks deal +22% critical damage and ignore 20% of enemy block.
  - Minor: Plunge Force (Trụy Lực). +12% critical damage.
  - Minor: Wind-Break (Phá Phong). Hits against Paralytic foes deal +10% damage.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Treading the Nine Empyreans (Cửu Tiêu Đạp Vân)** | keystone | Sky Height cap rises to 9; while at 5+ stacks, gain +15% evade and enemies suffer -15% accuracy against you | Your defense is reduced by 12% | Thanh Vân |
| **Falling Sky-Thunder Dive (Thiên Lôi Trụy Kích)** | keystone | Empyrean Thunder Plunge no longer consumes all stacks—it consumes only 3 stacks and fires an extra thunder shockwave (`c_trig` 0.40) | Your art cost is increased by 10% | Cửu Thiên Lôi |
| **Ten-Thousand-Li Wind Rider (Vạn Lý Ngự Phong)** | keystone | During the first 5 s of combat, gain +25% opening speed and +18% evade, and every evade grants 2 Sky Height stacks | Your ward efficiency is reduced by 15% | Phi Thăng |

## Rivalries & Synergies

- **Rival:** `am_tinh` (*Nine Abysses Submersion*) vs `cuu_tieu` (*Treading the Nine Empyreans*) — subterranean soul suppression vs high-altitude thunderous evasion.
- **Synergies:** Pairs naturally with evade-counter, lightning/pierce, and fast-tempo hit builds.

## World Trial

- **`ev_dao_trial_cuu_tieu`** (`on_arrive` at `wild`, `sect`, `ruin`): An ancient iron lightning pillar atop a cloud-piercing peak lashed by updrafts. Offers Glimpse (`cuu_tieu`), Resonance (+1 tree point), Dao Slip (`cuu_tieu`), or a quiet departure.
