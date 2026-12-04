# 244 · Minh Tâm Đạo · *Minh Tâm Chiếu Ảnh* (Way of the Mirror Mind)

> **Category:** `soul` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_bi_minh`
> **Road:** Minh Tâm Lộ (`accuracy_pct` +2.0)
> **Theme stats:** `accuracy_pct`, `soul_res_pct`, `evade_pct`, `block_rating`, `x_soul`, `resist_pct`, `dao_tam`, `ngo_tinh`

## Build directions

1. **Read-Stack Precision.** Accumulate Read stacks when hit or evading (`+4%` accuracy and `+3%` evade per stack), then ignore enemy evade at 6 stacks.
2. **Batch & Crit Dampening.** Decay consecutive hits in a batch (`10%` per hit), dampen incoming damage, and cap enemy critical multipliers at `140%`.
3. **Mirror Counter-Reflection.** Reflect the first hit of battle, return `12%` of soul damage taken, and fire free `0.55x` soul counters on evades or blocks.

## Facets

### 1. Chiếu Kính (Clear Mirror)
- **Small:** `accuracy_pct` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Kính Sáng (Bright Mirror): `accuracy_pct` +2.5 · Tâm Gương (Mirror Heart): `soul_res_pct` +2.5 · Soi Rõ (Clear Reflection): `accuracy_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Mirror-Heart Reflection (Tâm Kính Chiếu Hình).** Each hit you take or evade adds 1 Read stack (cap 6), granting +4% accuracy and +3% evade per stack.
  - Minor: Wipe the Mirror (Lau Bụi Kính). +12% accuracy.
  - Minor: Read the Form (Đọc Chiêu). +8% evade against repeated hits.

### 2. Hóa Kình (Dampen Force)
- **Small:** `resist_pct` +1.5 · `block_rating` +1.5
- **Stat notables:** Tiêu Lực (Dissipate Force): `resist_pct` +2.5 · Đỡ Gạt Nhẹ (Soft Parry): `block_rating` +2.5 · Trầm Tĩnh (Calm Absorption): `soul_res_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Mirror Dampening (Minh Kính Tiêu Lực).** Incoming hits lose 10% damage per consecutive hit in a batch and incoming critical damage is dampened by 15%.
  - Minor: Level Mirrorface (Gương Phẳng). +10% physical resistance.
  - Minor: Check Momentum (Hãm Thế). +10% block rating.

### 3. Phản Chiếu (Reflective Strike)
- **Small:** `x_soul` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Phản Quang (Reflected Light): `x_soul` +2.5 · Hồi Âm (Mirror Echo): `soul_res_pct` +2.5 · Kính Ảnh (Mirror Image): `x_soul` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Moon-in-Water Reflection (Kính Hoa Thủy Nguyệt).** Reflects the first enemy hit each fight and returns 12% of soul damage taken back to the attacker.
  - Minor: Mirror Glint (Ánh Kính). +10% soul damage.
  - Minor: Spirit Glass (Linh Kính). +10% soul resistance.

### 4. Đọc Tâm (Mind Reading)
- **Small:** `ngo_tinh` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Thấu Thị (Insightful Gaze): `ngo_tinh` +2.5 · Định Điểm (Pinpoint): `accuracy_pct` +2.5 · Tâm Ấn (Mind Seal): `dao_tam` +2.0, `x_soul` +1.5
- **Effects:**
  - **Major: Mirror-Mind Foresight (Minh Tâm Đọc Chiêu).** When the enemy fires an art, gain +15% evade and +15% accuracy for 3 s (once per 2 s).
  - Minor: Clear Edge (Sắc Bén). +10% soul damage against enemies with buffs.
  - Minor: Swift Study (Học Nhanh). +12% technique mastery gain rate.

### 5. Vô Song (Unclouded Stillness)
- **Small:** `dao_tam` +1.5 · `evade_pct` +1.5
- **Stat notables:** Bất Động Tâm (Still Heart): `dao_tam` +2.5 · Thoát Ảnh (Slip the Shadow): `evade_pct` +2.5 · Kính Viên (Round Mirror): `block_rating` +1.5, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Unclouded Mirror (Tâm Kính Bất Loạn).** When you are hit by a critical strike, gain +25% damage dampening and +15% soul resistance for 3 s (once per 3 s).
  - Minor: Poised Mirror (Vững Như Kính). +8% evade.
  - Minor: Self-Reflection (Tự Tỉnh). +10% spirit qi recovery during travel.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Clear Mirror Reveals True Nature (Minh Tâm Kiến Tánh)** | keystone | At 6 Read stacks, your hits ignore evade and gain +22% soul damage | Opening haste is disabled; you cannot act faster in the first 3 s | Chiếu Kính |
| **Still Water Knows No Waves (Thủy Kính Vô Ba)** | keystone | Enemy critical strikes against you cannot exceed 140% critical multiplier and grant you +15% soul resistance for 4 s | Your own critical chance is reduced by 12% | Hóa Kình |
| **Absolute Mirror Reflection (Tâm Kính Phản Chiếu)** | keystone | Whenever you evade or block an enemy art, immediately fire a free soul counter-hit (0.55x power, once per 2 s) | Max vitality is reduced by 10% | Phản Chiếu |

## Rivalries & Synergies

- **Rival:** `bi_minh` (*Still Water Knows No Waves*) vs `than_niem` (*One Thought Decides Heaven and Earth*) — capped crit reflection vs explosive opening crit.
- **Synergies:** Pairs naturally with counter-attack, high-evade, and anti-burst defensive builds.

## World Trial

- **`ev_dao_trial_bi_minh`** (`on_discover` at `ruin`, `sect`, `market`): A three-legged bronze mirror on a stone altar that reflects every subtle tremor of the soul. Offers Glimpse (`bi_minh`), Resonance (+1 tree point), Dao Slip (`bi_minh`), or a quiet departure.
