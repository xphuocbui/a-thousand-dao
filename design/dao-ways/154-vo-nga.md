# 154 · Vô Ngã Đạo · *Vô Ngã Tùy Phong* (Way of Selflessness)

> **Category:** `soul` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_vo_nga`
> **Road:** Vô Ngã Lộ (`evade_pct` +2.0)
> **Theme stats:** `evade_pct`, `basic_speed_pct`, `art_speed_pct`, `soul_res_pct`, `status_resist_pct`, `escape_pct`, `stealth`, `linh_luc_regen_pct`

## Build directions

1. **Flowing Evasion.** Stack Flow on every evade to compound evade chance and attack/art speed.
2. **Counter-Flow Strikes.** Turn every dodged blow into a glancing soul counter-hit and linh lực recovery.
3. **Unshielded Purity.** Forego block and ward shields to maximize raw evasion and damage dampening.

## Facets

### 1. Không Thân (Empty Vessel)
- **Small:** `evade_pct` +1.5 · `basic_speed_pct` +1.0
- **Stat notables:** Thân Như Không (Body Like Void): `evade_pct` +2.5 · Khinh Linh (Weightless Step): `basic_speed_pct` +2.5 · Thoát Xác (Shed the Shell): `evade_pct` +1.5, `escape_pct` +2.0
- **Effects:**
  - **Major: Selfless Evasion (Vô Ngã Tị Thế).** When you evade an attack, gain 1 Flow stack (cap 5) granting +4% evade and +4% speed per stack for 4 s.
  - Minor: Wind Slip (Lướt Gió). +6% evade.
  - Minor: Traceless Step (Bước Không Dấu). +10% escape chance.

### 2. Tùy Thuận (Effortless Flow)
- **Small:** `art_speed_pct` +1.5 · `linh_luc_regen_pct` +1.5
- **Stat notables:** Thuận Dòng (Follow the Current): `art_speed_pct` +2.5 · Vô Trở Ngại (Unobstructed): `linh_luc_regen_pct` +2.5 · Lưu Thủy Tâm (Flowing Water Mind): `art_speed_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Effortless Counter-Flow (Thuận Thế Phản Lưu).** When you evade an attack, immediately return a glancing counter hit (`c_trig` 0.35, once per 1 s).
  - Minor: Yielding Motion (Xuôi Thế). +8% art speed.
  - Minor: Self-Flowing Qi (Khí Tự Lưu). +8% linh lực regeneration.

### 3. Hóa Giải (Dissolving Impact)
- **Small:** `soul_res_pct` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Tan Lực (Disperse Force): `soul_res_pct` +2.5 · Không Chấp (Non-Attachment): `status_resist_pct` +2.5 · Nhẹ Tựa Lông (Feather Light): `evade_pct` +1.5, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Empty Heart Dissolves Force (Không Tâm Hóa Kình).** Hits you take deal 12% less damage and grant +10% evade against tick effects.
  - Minor: Untethered Mind (Tâm Không Vướng). +10% status resistance.
  - Minor: Soften the Blow (Giảm Chấn). +8% soul resistance.

### 4. Ẩn Hình (Fading Presence)
- **Small:** `stealth` +2.0 · `evade_pct` +1.0
- **Stat notables:** Phai Dấu (Fade the Trace): `stealth` +3.0 · Vô Ảnh Bộ (Shadowless Stride): `evade_pct` +2.5 · Hòa Vào Gió (Merge with Wind): `stealth` +1.5, `escape_pct` +2.0
- **Effects:**
  - **Major: Formless and Unseen (Vô Hình Vô Tướng).** At fight start and every 10 s, gain Veiled for 2.5 s (+18% evade).
  - Minor: Veil Aura (Thu Liễm Khí Tức). +12 stealth.
  - Minor: Quiet Wanderer (Tĩnh Lặng Đạo Đồ). +8% travel speed.

### 5. Giải Thoát (Utter Release)
- **Small:** `basic_speed_pct` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Rũ Bỏ (Cast Off): `status_resist_pct` +2.5 · Nhanh Như Chớp (Swift Release): `basic_speed_pct` +2.5 · Tự Tại (Free and Easy): `evade_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Selfless Liberation (Vô Ngã Giải Thoát).** When you evade an attack, restore 2% max linh lực (once per 1.5 s).
  - Minor: Weightless Body (Thân Nhẹ Tâm An). +8% basic speed.
  - Minor: Unbound by Time (Không Bị Trói). +10% timer resistance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Body Becomes Emptiness (Thân Hóa Hư Vô)** | keystone | Gain +15% evade; evading an attack grants a 25% chance to cleanse 1 debuff | Block rating is reduced to 0 (`no_block`) | Không Thân |
| **Formless Beats Form (Vô Chiêu Thắng Hữu Chiêu)** | keystone | Effortless Counter-Flow has no cooldown reduction penalty and deals +25% counter damage | Your max health is reduced by 10% | Tùy Thuận |
| **Myriad Arts Cannot Touch (Vạn Pháp Bất Xâm)** | keystone | While you have no ward shield, gain +18% evade and +15% incoming damage dampening | Cannot benefit from cast ward shields (`ward_pct` -50%) | Hóa Giải |

## Rivalries & Synergies

- **Rival:** `chan_nga` (*Unstained Through Myriad Kalpas*) vs `vo_nga` (*Body Becomes Emptiness*) — sovereign unshakeable self vs ego-dissolving emptiness.
- **Synergies:** Pairs naturally with evade-counter, stealth, and high-speed martial or soul builds.

## World Trial

- **`ev_dao_trial_vo_nga`** (`on_fight_end` at `forest`, `mountain`, `ruin`): A single dry leaf drifting soundlessly through a whirlwind without touching a single wind-edge. Offers Glimpse (`vo_nga`), Resonance (+1 tree point), Dao Slip (`vo_nga`), or a quiet departure.
