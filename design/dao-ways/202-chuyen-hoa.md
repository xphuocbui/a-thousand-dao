# 202 · Chuyển Hóa Đạo · *Ngũ Khí Tương Sinh* (Way of Elemental Transmutation)

> **Category:** `element` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_chuyen_hoa`
> **Road:** Ngũ Hành Chuyển Lộ (`element_affinity_pct` +2.0)
> **Theme stats:** `element_affinity_pct`, `stack_effect_pct`, `stack_duration_pct`, `resist_pct`, `resist_pen_pct`, `status_duration_pct`, `alchemy_success`, `attack_pct`

## Build directions

1. **Five-Phase Generating Loop.** Trigger *Five-Phase Generation* and *Five-Qi Generating Seal* to chain elemental buff stacks into escalating damage and extended durations.
2. **Least-Resisted Adaptation.** Use *Least-Resisted Shift* and *Ten-Thousand Arts Return to Origin* to automatically strike the enemy's weakest elemental resistance.
3. **Debuff-to-Buff Alchemy.** Cleanse incoming ailments into elemental fuel via *Turn Foe's Element*, *Refine Flux to Power*, and *Reversing the Elemental Tide*.

## Facets

### 1. Tương Sinh (Generating Cycle)
- **Small:** `element_affinity_pct` +1.5 · `stack_effect_pct` +1.5
- **Stat notables:** Mộc Sinh Hỏa (Wood Feeds Fire): `element_affinity_pct` +2.5 · Lưu Chuyển (Cycle Flow): `stack_effect_pct` +2.5 · Ngũ Hành Hòa (Five-Phase Harmony): `element_affinity_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Five-Phase Generation (Ngũ Hành Luân Chuyển).** Whenever you gain an elemental buff stack, gain a cycling next-phase buff stack (once per 2.5 s).
  - Minor: Elemental Echo (Cộng Hưởng Ngũ Hành). +10% elemental damage.
  - Minor: Deep Stack (Tầng Khí Sâu). +10% stack potency.

### 2. Chuyển Linh (Essence Shift)
- **Small:** `resist_pen_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Xuyên Kháng (Pierce Resistance): `resist_pen_pct` +2.5 · Chuyển Thế (Shift the Edge): `attack_pct` +2.5 · Hòa Lực (Blended Force): `element_affinity_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Least-Resisted Shift (Chuyển Khí Xuyên Hư).** Your elemental hits adapt toward the foe's weakest resistance and gain +12% resistance penetration.
  - Minor: Find the Crack (Tìm Kẽ Hở). +8% resistance penetration.
  - Minor: Fluid Essence (Linh Hoạt). +8% attack.

### 3. Hóa Giải (Elemental Dissolution)
- **Small:** `resist_pct` +1.5 · `stack_duration_pct` +1.5
- **Stat notables:** Tiêu Tán (Disperse the Blow): `resist_pct` +2.5 · Giữ Tầng (Hold the Phase): `stack_duration_pct` +2.5 · Thu Khí (Absorb the Spark): `resist_pct` +1.5, `element_affinity_pct` +1.5
- **Effects:**
  - **Major: Turn Foe's Element (Hóa Địch Vi Kỷ).** Every 5 s, cleanse 1 debuff and gain 1 Water buff stack.
  - Minor: Absorb Residue (Hấp Thu). +10% all resistances.
  - Minor: Prolonged Phase (Kéo Dài). +10% stack duration.

### 4. Luyện Nguyên (Primal Refinement)
- **Small:** `alchemy_success` +1.5 · `status_duration_pct` +1.5
- **Stat notables:** Luyện Dược (Refine the Pill): `alchemy_success` +2.5 · Ngưng Độc (Condense Essence): `status_duration_pct` +2.5 · Thuần Hóa (Pure Distillation): `stack_effect_pct` +1.5, `status_duration_pct` +1.5
- **Effects:**
  - **Major: Refine Flux to Power (Luyện Hư Hóa Thực).** Every 4 s, cleanse 1 debuff to gain 1 Wood buff stack and +15% damage for 3 s.
  - Minor: Steady Crucible (Lò Đan Thuận). +10% alchemy success rate.
  - Minor: Seed the Flame (Ươm Mầm). +10% status duration.

### 5. Ngưng Hình (Crystallized Form)
- **Small:** `stack_duration_pct` +1.5 · `resist_pct` +1.0
- **Stat notables:** Định Tầng (Anchor the Phase): `stack_duration_pct` +2.5 · Ngưng Giáp (Phase Armor): `resist_pct` +2.0 · Tụ Hình (Coalesce): `element_affinity_pct` +1.5, `stack_duration_pct` +1.5
- **Effects:**
  - **Major: Five-Phase Coalescence (Ngũ Khí Ngưng Thân).** Every 6 s, gain 1 Earth buff stack and +12% all resistances for 4 s.
  - Minor: Enduring Phase (Bền Tầng). +12% stack duration.
  - Minor: Anchor Stack (Kháng Tước). +15% cleanse resistance on your buffs.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Five-Qi Generating Seal (Ngũ Khí Tương Sinh Ấn)** | keystone | Every elemental buff you gain grants +6% damage (up to 5 stacks) and +25% stack duration | Physical non-elemental damage is reduced by 20% | Tương Sinh |
| **Ten-Thousand Arts Return to Origin (Vạn Pháp Quy Nguyên Chuyển)** | keystone | All your attacks convert to the foe's least-resisted element and gain +20% resistance penetration | Your own elemental resistances are reduced by 10% | Chuyển Linh |
| **Reversing the Elemental Tide (Nghịch Chuyển Âm Dương)** | keystone | Whenever a status is applied to you, strip 1 buff from the foe and gain 1 Metal buff stack (once per 2 s) | Your max health is reduced by 10% | Hóa Giải |

## Rivalries & Synergies

- **Rival:** `chuyen_hoa` (*Five-Qi Generating Seal*) vs `song_hanh` (*Twin Shadows, One Strike*) — solo elemental transmutation vs dual-actor companion choreography.
- **Synergies:** Pairs naturally with `luu_truyen` (cleanse resistance) and `am_duong` (elemental balance).

## World Trial

- **`ev_dao_trial_chuyen_hoa`** (`on_secret_realm` at `ruin`, `herb_valley`, `sect`): A stone altar bearing five rotating pillars of Metal, Wood, Water, Fire, and Earth. Offers Glimpse (`chuyen_hoa`), Resonance (+1 tree point), Dao Slip (`chuyen_hoa`), or a quiet departure.
