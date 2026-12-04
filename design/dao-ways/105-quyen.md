# 105 · Quyền Đạo · *Thiết Quyền Chấn Nhạc* (Way of the Iron Fist)

> **Category:** `arms` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_quyen`
> **Road:** Thiết Quyền Lộ (`attack_pct` +2.0)
> **Theme stats:** `attack_pct`, `basic_speed_pct`, `crit_damage_pct`, `khi_huyet_pct`, `block_rating`, `resist_pen_pct`, `defense_pct`, `accuracy_pct`

## Build directions

1. **Combo Momentum.** Build Fist Momentum per consecutive hit landed, scaling up to +30% damage (or guaranteed crits at 10 stacks).
2. **Shock Tremor.** Every 5th hit unleashes a concussive shockwave and presses the foe's guard.
3. **Unmoved Vajra.** Root into a low horse stance that refuses displacement and turns incoming hits into extra momentum.

## Facets

### 1. Thiết Cốt (Iron Knuckle)
- **Small:** `attack_pct` +1.5 · `khi_huyet_pct` +1.5
- **Stat notables:** Nắm Đấm Thép (Steel Fist): `attack_pct` +2.5 · Gân Cốt Cứng (Tempered Sinew): `khi_huyet_pct` +2.5 · Đập Đá (Stone Breaker): `attack_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Stone-Crushing Fist (Thiết Quyền Toái Thạch).** Your basic hits deal +15% more damage and apply 1 Eroded stack for 4 s (once per 1 s).
  - Minor: Straight Jab (Đấm Thẳng). +10% basic attack coefficient.
  - Minor: Iron Skin (Da Dày Thịt Chắc). +8% defense.

### 2. Liên Quyền (Chain Combo)
- **Small:** `basic_speed_pct` +1.5 · `accuracy_pct` +1.0
- **Stat notables:** Liên Hoàn (Relentless Chain): `basic_speed_pct` +2.5 · Không Kẽ Hở (No Opening): `accuracy_pct` +2.5 · Quyền Phong (Fist Gale): `basic_speed_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Stacking Fist Momentum (Bá Quyền Điệp Thế).** Each consecutive hit you land builds 1 Fist Momentum stack (cap 10), granting +3% damage per stack; being evaded halves your stacks.
  - Minor: Combo Rhythm (Nhịp Quyền). +8% basic speed.
  - Minor: Opening Jab (Khởi Quyền). Start each fight with 3 Fist Momentum stacks.

### 3. Chấn Kình (Shock Tremor)
- **Small:** `crit_damage_pct` +2.0 · `resist_pen_pct` +1.0
- **Stat notables:** Kình Lực Ngầm (Internal Force): `resist_pen_pct` +2.5 · Chấn Đập (Concussive Blow): `crit_damage_pct` +3.0 · Phá Nội (Internal Rupture): `attack_pct` +1.5, `crit_damage_pct` +2.0
- **Effects:**
  - **Major: Mountain-Shaking Tremor (Chấn Sơn Kình).** Every 5th hit triggers a shockwave free hit (`c_trig` 0.55) and applies 1 Pressed stack for 2 s.
  - Minor: Aftershock (Dư Chấn). Your crits deal +15% crit damage.
  - Minor: Resonant Knuckle (Đập Vang). +8% armor penetration.

### 4. Trầm Bộ (Sunken Stance)
- **Small:** `block_rating` +1.5 · `defense_pct` +1.5
- **Stat notables:** Đứng Vững (Rooted Horse Stance): `block_rating` +2.5 · Thân Như Bàn Thạch (Boulder Body): `defense_pct` +2.5 · Chịu Đòn (Iron Guard): `khi_huyet_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Unmoved Vajra Stance (Bất Động Kim Cương Thế).** You cannot be pushed or moved; while you hold 5+ Fist Momentum, take 12% less damage from hits.
  - Minor: Low Center (Hạ Trọng Tâm). +8 block rating.
  - Minor: Daily Forms (Tập Quyền Hằng Ngày). +4% cultivation speed.

### 5. Huyết Quyền (Bloodied Knuckle)
- **Small:** `khi_huyet_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Máu Nóng (Boiling Blood): `khi_huyet_pct` +2.5 · Quyền Sinh Lực (Vitality Strike): `attack_pct` +2.5 · Bất Khuất (Unyielding): `khi_huyet_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Bloodied Knuckle Surge (Huyết Quyền Phản Chấn).** When you are hit below 50% health, gain 2 Fist Momentum stacks and +15% damage for 4 s (once per 3 s).
  - Minor: Brace (Gồng Mình). When hit, gain +5 block rating for 3 s.
  - Minor: Iron-Fist Will (Ý Chí Sắt). +8% max health.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Unbroken Ten-Fist Chain (Thập Liên Bất Đoạn)** | keystone | Fist Momentum cap doubles to 20 and never decays on misses; at 20 stacks, your hits always crit | You cannot evade attacks | Liên Quyền |
| **One Fist Splits the Mountain (Nhất Quyền Khai Sơn)** | keystone | Mountain-Shaking Tremor triggers every 3rd hit and ignores block | Your art speed is reduced by 20% | Chấn Kình |
| **Indestructible Iron Fist (Cương Quyền Bất Hoại)** | keystone | While above 40% health, blocking an attack grants 1 Earth buff stack and fires a free fist counter (`c_trig` 0.45, once per 1 s) | Your ward shields are 30% weaker | Trầm Bộ |

## Rivalries & Synergies

- **Rival:** `tan_parasol` (*Unbroken Spirit Parasol*) vs `quyen` (*Unbroken Ten-Fist Chain*) — double-block deflection vs relentless fist combo.
- **Synergies:** Thrives with basic-attack speed and body-tempering ways.

## World Trial

- **`ev_dao_trial_quyen`** (`on_arrive` at `mountain`, `sect`, `ruin`): A black iron-stone stele bearing nine overlapping fist impressions. Offers Glimpse (`quyen`), Resonance (+1 tree point), Dao Slip (`quyen`), or a quiet departure.
