# 135 · Nhật Thực Đạo · *Nhật Thực Thiên Quang* (Way of the Eclipse)

> **Category:** `heaven` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_nhat_thuc`
> **Road:** Nhật Thực Lộ (`crit_chance_pct` +2.0)
> **Theme stats:** `accuracy_pct`, `evade_pct`, `crit_chance_pct`, `crit_damage_pct`, `attack_pct`, `resist_pen_pct`, `pierce_pct`, `art_speed_pct`

## Build directions

1. **Umbral Veil Evasion.** Open fights and cycle every 8 s into Eclipse Veil, stacking `Veiled`, Shadow Veil (`dark` buff), `Blinded`, and Shadow Erosion (`dark` debuff) while unleashing counter Light flares on evaded attacks.
2. **Corona Supernova Crits.** Time Blazing Corona Eruption bursts (first at 3 s, every 8 s) to punish Blinded & Eroded foes with amplified Light/Darkness critical strikes, ward bypass, and linh lực siphon.
3. **Twin-Phase Quang + Ám Rhythm.** Alternate between defensive Umbra evasion and offensive Corona surges every 3 hits, pairing cleanly with `nhat_thuc_huyen_quang_kinh` (*Eclipse Profound Radiance Canon*) and `nhat_nguyet_thuc_kinh` (*Sun-Moon Eclipse Mirror*).

## Facets

### 1. Ám Nhật (Darkening Sun)
- **Small:** `evade_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Thực Ảnh (Eclipse Shadow): `evade_pct` +2.5 · Hắc Mục (Darkened Gaze): `accuracy_pct` +2.5 · Bán Ảnh (Penumbra Step): `evade_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Eclipse Veil (Nhật Thực Tế Nhật).** At fight start and every 8 s, enter Eclipse Veil for 3.5 s, gaining `Veiled`, +22% evade, and +2 Shadow Veil (Darkness) buff stacks, while applying 1 `Blinded` and 1 Shadow Erosion (Darkness) debuff stack to the foe.
  - Minor: Shadow Crescent (Nguyệt Ảnh Già Thiên). +10% evade; your Darkness (Chaos) hits grant 1 Shadow Veil (Darkness) buff stack for 6 s (once per 2 s).
  - Minor: Dimmed Gaze (Ảm Mục). Your hits have a 30% chance to apply 1 `Blinded` stack for 3 s (once per 1.5 s); Light and Darkness hits always apply 1 `Blinded` stack (once per 2.5 s).

### 2. Nhật Quán (Corona Halo)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +2.0
- **Stat notables:** Kim Ô Quán (Golden Corona): `crit_chance_pct` +2.5 · Liệt Dương (Blazing Rim): `crit_damage_pct` +3.5 · Quang Bạo (Solar Flare): `crit_chance_pct` +1.5, `attack_pct` [`light`] +1.5
- **Effects:**
  - **Major: Blazing Corona Eruption (Nhật Miện Bộc Phát).** Every 8 s (first at 3 s), unleash a 4 s Corona surge granting +25% crit chance, +40% crit damage, and +14% more Light and Darkness damage.
  - Minor: Solar Rim (Quang Viền). +8% crit chance (+10% additional crit chance for Light and Darkness hits).
  - Minor: Corona Spark (Hỏa Hoa Nhật Miện). Your crits deal +25% crit damage against `Blinded` foes, plus +10% crit damage per Shadow Erosion stack on the foe (up to +50%).

### 3. Thiên Cẩu (Celestial Hound Devour)
- **Small:** `attack_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Thực Nhật (Sun-Eater): `attack_pct` +2.5 · Xuyên Vân (Pierce the Cloud): `pierce_pct` +2.5 · Ám Phệ (Shadow Fang): `attack_pct` [`chaos`] +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Devour the Light (Thiên Cẩu Thực Nhật).** Hitting a `Blinded`, `Eroded`, or Shadow-Eroded foe drains 3% of their max linh lực to yourself, inflicts 1 `Eroded` stack (4 s), and grants +18% more damage for 2.5 s (once per 2 s).
  - Minor: Piercing Eclipse (Thực Quang Xuyên Phá). +10% pierce; your Light hits bypass 15% of enemy ward shields.
  - Minor: Umbral Bite (Ám Thực). +12% more damage against `Blinded` foes, plus +4% more damage per `Eroded` stack on the foe (up to +20%).

### 4. Hoàn Quang (Returning Radiance)
- **Small:** `art_speed_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Phục Minh (Returning Dawn): `art_speed_pct` +2.5 · Thấu Quang (Penetrating Ray): `resist_pen_pct` +2.5 · Tinh Quang (Starlight Pulse): `art_speed_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Dawn After Totality (Toàn Thực Phục Quang).** When you fire an art, restore 4% max linh lực, cleanse 1 debuff stack, and gain +15% art speed for 4 s (once per 3 s).
  - Minor: Penetrating Ray (Xuyên Quang). +50 resist penetration (+100 total for Light and Darkness hits).
  - Minor: Eclipse Foresight (Chiêm Tinh Thực Nhật). During world events, sense celestial omens more clearly (+10% escape).

### 5. Tinh Huy (Star-Shadow Alignment)
- **Small:** `evade_pct` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Giao Thực (Conjunction): `evade_pct` +2.0, `crit_chance_pct` +1.5 · Lệ Quang (Sharp Corona): `accuracy_pct` +2.5 · Nguyệt Miện (Lunar Rim): `crit_damage_pct` +3.0
- **Effects:**
  - **Major: Umbral Counter-Flare (Bản Ảnh Phản Diệu).** When you evade an attack, loose a counter Light flare (`c` 0.65) that applies 1 `Blinded` stack (3 s) and restores 2% max linh lực (once per 1.2 s).
  - Minor: Penumbra Stride (Bán Ảnh Bộ). +8% evade and +10% tick evade.
  - Minor: Eclipse Sharp Sight (Lệ Nhãn). +15% accuracy and +1.5% max linh lực restored on crit.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Total Eclipse Totality (Toàn Nhật Thực Cảnh)** | keystone | At fight start, become untargetable for 2 s and gain 3 Shadow Veil stacks; during Eclipse Veil gain +25% evade and +20% tick evade | You cannot hold a body shield | Ám Nhật |
| **Corona Supernova (Nhật Miện Phần Thiên)** | keystone | Your crits against Blinded foes deal +35% more damage, refresh Blinded (3 s), and inflict 1 Eroded stack (4 s) | Your basic attacks deal 15% less damage | Nhật Quán |
| **Twin-Phase Orbit (Nhật Nguyệt Giao Thực)** | keystone | Every 3rd hit toggles between Umbra (+18% evade, +2 Shadow Veil stacks) and Corona (+25% more damage, +15% art speed for 4 s) phases | Your block rating is reduced by 20 | Thiên Cẩu |

## Rivalries & Synergies

- **Rivals:** `thai_co` (*Immovable Primordial Peak*) and `son_ha` (*Nine-Peak Sovereign*) — untargetable eclipse evasion vs immovable monolith defense.
- **Synergies:** Premier Light (`quang`) + Darkness (`am`) Heaven Way. Pairs directly with `nhat_thuc_huyen_quang_kinh` (*Eclipse Profound Radiance Canon*) and `nhat_nguyet_thuc_kinh` (*Sun-Moon Eclipse Mirror*), turning `Blinded` + `Shadow Veil` + `Shadow Erosion` into guaranteed evasion counter-flares and amplified Corona crits.

## World Trial

- **`ev_dao_trial_nhat_thuc`** (`on_discover` at `ruin`, `mountain`, `shrine`): A black-bronze sundial casting a noon eclipse with a golden corona rim. Offers Glimpse (`nhat_thuc`), Resonance (+1 tree point), Dao Slip (`nhat_thuc`), or quiet departure.
