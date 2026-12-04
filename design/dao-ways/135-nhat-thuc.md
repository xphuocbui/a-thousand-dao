# 135 · Nhật Thực Đạo · *Nhật Thực Thiên Quang* (Way of the Eclipse)

> **Category:** `heaven` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_nhat_thuc`
> **Road:** Nhật Thực Lộ (`crit_chance_pct` +2.0)
> **Theme stats:** `accuracy_pct`, `evade_pct`, `crit_chance_pct`, `crit_damage_pct`, `attack_pct`, `resist_pen_pct`, `pierce_pct`, `art_speed_pct`

## Build directions

1. **Umbral Veil Evasion.** Open fights and cycle every 10 s into Eclipse Veil, stacking evade, Blinded on foes, and counter-flares on dodged attacks.
2. **Corona Supernova Crits.** Time Blazing Corona Eruption bursts to punish Blinded foes with amplified critical strikes and linh lực drain.
3. **Twin-Phase Rhythm.** Alternate between defensive Umbra evasion and offensive Corona surges every 4 hits.

## Facets

### 1. Ám Nhật (Darkening Sun)
- **Small:** `evade_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Thực Ảnh (Eclipse Shadow): `evade_pct` +2.5 · Hắc Mục (Darkened Gaze): `accuracy_pct` +2.5 · Bán Ảnh (Penumbra Step): `evade_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Eclipse Veil (Nhật Thực Tế Nhật).** At fight start and every 10 s, enter Eclipse Veil for 3 s, gaining +20% evade and applying 1 Blinded stack to the foe.
  - Minor: Shadow Crescent (Nguyệt Ảnh Già Thiên). +8% evade.
  - Minor: Dimmed Gaze (Ảm Mục). Your hits have a 25% chance to apply 1 Blinded stack for 2.5 s (once per 2 s).

### 2. Nhật Quán (Corona Halo)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +2.0
- **Stat notables:** Kim Ô Quán (Golden Corona): `crit_chance_pct` +2.5 · Liệt Dương (Blazing Rim): `crit_damage_pct` +3.5 · Quang Bạo (Solar Flare): `crit_chance_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Blazing Corona Eruption (Nhật Miện Bộc Phát).** Every 10 s, unleash a 4 s Corona surge granting +25% crit chance and +35% crit damage.
  - Minor: Solar Rim (Quang Viền). +6% crit chance.
  - Minor: Corona Spark (Hỏa Hoa Nhật Miện). Your crits deal +15% crit damage against Blinded foes.

### 3. Thiên Cẩu (Celestial Hound Devour)
- **Small:** `attack_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Thực Nhật (Sun-Eater): `attack_pct` +2.5 · Xuyên Vân (Pierce the Cloud): `pierce_pct` +2.5 · Ám Phệ (Shadow Fang): `attack_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Devour the Light (Thiên Cẩu Thực Nhật).** Hitting a Blinded or Veiled foe drains 12 linh lực and boosts your next hit by +18% damage (once per 2 s).
  - Minor: Piercing Eclipse (Thực Quang Xuyên Phá). +8% pierce.
  - Minor: Umbral Bite (Ám Thực). +10% attack against Blinded foes.

### 4. Hoàn Quang (Returning Radiance)
- **Small:** `art_speed_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Phục Minh (Returning Dawn): `art_speed_pct` +2.5 · Thấu Quang (Penetrating Ray): `resist_pen_pct` +2.5 · Tinh Quang (Starlight Pulse): `art_speed_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Dawn After Totality (Toàn Thực Phục Quang).** When you fire an art, restore 4% max linh lực and gain +12% art speed for 4 s (once per 3 s).
  - Minor: Penetrating Ray (Xuyên Quang). +10% resist penetration.
  - Minor: Eclipse Foresight (Chiêm Tinh Thực Nhật). During world events, sense celestial omens more clearly (+10% escape).

### 5. Tinh Huy (Star-Shadow Alignment)
- **Small:** `evade_pct` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Giao Thực (Conjunction): `evade_pct` +2.0, `crit_chance_pct` +1.5 · Lệ Quang (Sharp Corona): `accuracy_pct` +2.5 · Nguyệt Miện (Lunar Rim): `crit_damage_pct` +3.0
- **Effects:**
  - **Major: Umbral Counter-Flare (Bản Ảnh Phản Diệu).** When you evade an attack, loose a counter solar-shadow strike (`c_trig` 0.45, once per 1.2 s).
  - Minor: Penumbra Stride (Bán Ảnh Bộ). +6% evade.
  - Minor: Eclipse Sharp Sight (Lệ Nhãn). +12% accuracy.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Total Eclipse Totality (Toàn Nhật Thực Cảnh)** | keystone | At fight start, become untargetable for 1.5 s and gain +25% evade during Eclipse Veil | Your max body shield is reduced by 20% | Ám Nhật |
| **Corona Supernova (Nhật Miện Phần Thiên)** | keystone | Your crits against Blinded foes deal +35% more damage and refresh Blinded | Your non-crit hits deal 15% less damage | Nhật Quán |
| **Twin-Phase Orbit (Nhật Nguyệt Giao Thực)** | keystone | Every 4th hit toggles between Umbra (+15% evade) and Corona (+25% damage) phases | Your ward shield efficiency is reduced by 25% | Thiên Cẩu |

## Rivalries & Synergies

- **Rivals:** `thai_co` (*Immovable Primordial Peak*) and `son_ha` (*Nine-Peak Sovereign*) — untargetable eclipse evasion vs immovable monolith defense.
- **Synergies:** Pairs strongly with `quang` / `am` arts, crit-linh lực setups, and high-evade counter builds.

## World Trial

- **`ev_dao_trial_nhat_thuc`** (`on_discover` at `ruin`, `mountain`, `shrine`): A black-bronze sundial casting a noon eclipse with a golden corona rim. Offers Glimpse (`nhat_thuc`), Resonance (+1 tree point), Dao Slip (`nhat_thuc`), or quiet departure.
