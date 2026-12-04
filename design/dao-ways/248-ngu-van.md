# 248 · Ngũ Vận Đạo · *Ngũ Vận Lục Khí* (Way of the Five Heavenly Motions)

> **Category:** `heaven` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_ngu_van`
> **Road:** Ngũ Vận Lộ (`element_affinity_pct` +2.0)
> **Theme stats:** `element_affinity_pct`, `stack_effect_pct`, `stack_duration_pct`, `attack_pct`, `resist_pct`, `resist_pen_pct`, `linh_luc_regen_pct`, `cultivation_speed_pct`

## Build directions

1. **Seasonal Escalation.** Accumulate Cosmic Motion stacks every 3 pulses (up to 10 or 14) to scale elemental affinity, attack, resistance, and stack duration simultaneously.
2. **Elemental Stack Potency.** At 5+ Cosmic Motion stacks, unleash Summer Fire Zenith and Autumn Metal Edge to apply Burn, Eroded, and Drowned with amplified stack potency.
3. **Deep Winter Reservoir.** Hit 10 Cosmic Motion stacks to restore 10% max linh lực and lock in +20% elemental affinity for extended boss encounters.

## Facets

### 1. Giáp Mộc (Spring Wood)
- **Small:** `element_affinity_pct` +1.5 · `linh_luc_regen_pct` +1.0
- **Stat notables:** Xuân Sinh (Spring Awakening): `element_affinity_pct` +2.5 · Thanh Dương (Azure Growth): `linh_luc_regen_pct` +2.5 · Mộc Vận Trường (Long Wood Motion): `stack_duration_pct` +1.5, `cultivation_speed_pct` +2.0
- **Effects:**
  - **Major: Spring Wood Escalation (Giáp Mộc Sinh Phát).** Every 3 pulses in combat, gain 1 Cosmic Motion stack (cap 10, +3% elemental affinity and +2% attack per stack).
  - Minor: Vital Sprout (Sinh Khí). +12% linh lực regeneration.
  - Minor: Seasonal Nourishment (Dưỡng Nguyên). Gain +8% cultivation speed during seasonal shifts.

### 2. Bính Hỏa (Summer Fire)
- **Small:** `attack_pct` +1.5 · `stack_effect_pct` +1.5
- **Stat notables:** Hạ Trưởng (Summer Surge): `attack_pct` +2.5 · Viêm Dương (Blazing Zenith): `stack_effect_pct` +2.5 · Hỏa Vận Sí (Fierce Fire Motion): `element_affinity_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Summer Fire Zenith (Bính Hỏa Thăng Đằng).** At 5+ Cosmic Motion stacks, your elemental hits gain +18% stack potency and apply 1 Burn stack (once per 2 s).
  - Minor: Thermal Current (Nhiệt Lưu). +12% stack potency.
  - Minor: Sunlit Flare (Dương Sí). +10% attack.

### 3. Mậu Thổ (Late-Summer Earth)
- **Small:** `resist_pct` +1.5 · `stack_duration_pct` +1.5
- **Stat notables:** Trường Hạ Tĩnh (Late-Summer Calm): `resist_pct` +2.5 · Thổ Đôn Hậu (Sturdy Earth): `stack_duration_pct` +2.5 · Trung Ương Trấn (Central Anchor): `resist_pct` +1.5, `element_affinity_pct` +1.5
- **Effects:**
  - **Major: Central Earth Stabilization (Mậu Thổ Hóa Dục).** Each Cosmic Motion stack also grants +2% all resistance and +2% stack duration.
  - Minor: Enduring Earth (Hậu Đức). +10% all resistance.
  - Minor: Long Duration (Trì Cửu). +12% stack duration.

### 4. Canh Kim (Autumn Metal)
- **Small:** `resist_pen_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Thu Thu Liễm (Autumn Harvest): `resist_pen_pct` +2.5 · Bạch Đế Lệnh (White Emperor Edge): `attack_pct` +2.5 · Kim Vận Túc Sát (Crisp Metal Motion): `resist_pen_pct` +1.5, `element_affinity_pct` +1.5
- **Effects:**
  - **Major: Autumn Metal Edge (Canh Kim Túc Sát).** Every 4th hit at 4+ Cosmic Motion stacks gains +22% resistance penetration and applies 1 Eroded stack for 4 s.
  - Minor: Sharp Autumn Wind (Thu Phong Sắc). +10% resistance penetration.
  - Minor: Tempered Metal (Kim Cương Ý). +8% elemental affinity.

### 5. Nhâm Thủy (Winter Water)
- **Small:** `linh_luc_regen_pct` +1.5 · `stack_duration_pct` +1.0
- **Stat notables:** Đông Tàng (Winter Storage): `linh_luc_regen_pct` +2.5 · Huyền Minh (Dark Abyssal Tide): `element_affinity_pct` +2.5 · Thủy Vận Miên Trường (Enduring Water Motion): `stack_duration_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Winter Water Reservoir (Nhâm Thủy Tàng Nguyên).** When Cosmic Motion reaches 10 stacks, restore 10% max linh lực and gain +20% elemental affinity for the rest of the fight (once per fight).
  - Minor: Stored Essence (Tàng Khí). +10% elemental affinity.
  - Minor: Deep Current (Hàn Lưu). Your hits apply 1 Drowned stack for 3 s (once per 2 s).

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Five Motions Mutual Generation (Ngũ Vận Tương Sinh)** | keystone | Cosmic Motion stacks build twice as fast and each stack grants an extra +2% stack potency | During the first 3 s of combat, you deal 15% less damage | Giáp Mộc |
| **Six Qi Seasonal Cycle (Lục Khí Tuần Hoàn)** | keystone | At 6+ Cosmic Motion stacks, firing an art emits an elemental echo hit (`c_trig` 0.45, once per 1.5 s) | Your basic hit damage is reduced by 15% | Bính Hỏa |
| **Endless Annual Flux (Tuế Vận Trường Lưu)** | keystone | Cosmic Motion cap increases to 14; above 10 stacks, gain +3% healing received and +3% resistance per extra stack | Your art cost is increased by 12% | Nhâm Thủy |

## Rivalries & Synergies

- **Rival:** `vinh_hang` (*Untouched by the Ages*) vs `ngu_van` (*Five Motions Mutual Generation*) — timeless stasis vs ceaseless seasonal flux.
- **Synergies:** Ideal for elemental status-stacking and long-fight scaling builds.

## World Trial

- **`ev_dao_trial_ngu_van`** (`on_arrive` at `wild`, `sect`, `ruin`): An ancient five-pillared stone pavilion where spiritual qi cycles through all five seasonal motions. Offers Glimpse (`ngu_van`), Resonance (+1 tree point), Dao Slip (`ngu_van`), or a quiet departure.
