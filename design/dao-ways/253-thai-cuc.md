# 253 · Thái Cực Đạo · *Thái Cực Viên Chuyển* (Way of the Supreme Ultimate)

> **Category:** `heaven` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_thai_cuc`
> **Road:** Vô Cực Lộ (`block_rating` +2.0)
> **Theme stats:** `block_rating`, `evade_pct`, `defense_pct`, `attack_pct`, `ward_efficiency_pct`, `body_shield_pct`, `resist_pct`, `dao_tam`

## Build directions

1. **Circular Soft-Hard Parry.** Alternate blocks and evades with *Yin-Yang Mutual Aid* (+12% evade after block, +15% block after evade) while building Taiji Momentum.
2. **Borrowed Force Counter.** Reflect 25% of foe art damage with *Redirect Borrowed Force* and trigger free counter strikes with *Four Taels Move a Thousand Catties*.
3. **Hard-Force Release.** Spend 3 Taiji Momentum stacks on *Hard-Force Counter* for +30% damage and Off-Guard, or stack up to 10 with *Supreme Ultimate Harmony*.

## Facets

### 1. Tả Nhu (Yielding Softness)
- **Small:** `evade_pct` +1.5 · `ward_efficiency_pct` +1.5
- **Stat notables:** Nhu Thủy Hóa Kình (Water Yields to Force): `evade_pct` +2.5 · Miên Chưởng Hộ Thân (Silk-Palm Ward): `ward_efficiency_pct` +3.0 · Lấy Nhu Khắc Cương (Soft Overcomes Hard): `defense_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Yielding Force Absorption (Nhu Kình Hóa Giải).** When you block or evade a hit, gain 1 Taiji Momentum stack (cap 6) and dampen the next incoming hit by 10% (once per 1 s).
  - Minor: Soft Step (Nhu Bộ). +6% evade.
  - Minor: Gentle Deflection (Khinh Hóa). +10% ward efficiency.

### 2. Hữu Cương (Unyielding Hardness)
- **Small:** `block_rating` +1.5 · `attack_pct` +1.5
- **Stat notables:** Cương Kình Bộc Phát (Hard-Force Burst): `attack_pct` +2.5 · Bàn Thạch Định Trụ (Stone Pillar Stance): `block_rating` +3.0 · Nhu Trung Hữu Cương (Steel in Silk): `block_rating` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Hard-Force Counter (Cương Kình Phản Chấn).** When you hold 4+ Taiji Momentum stacks, your next hit consumes 3 stacks to deal +30% damage and apply 1 Off-Guard stack for 3 s.
  - Minor: Coiled Force (Tụ Kình). +10% attack.
  - Minor: Firm Palm (Định Chưởng). +12% block rating.

### 3. Viên Chuyển (Circular Flow)
- **Small:** `defense_pct` +1.5 · `body_shield_pct` +1.5
- **Stat notables:** Vòng Tròn Bất Đoạn (Unbroken Circle): `defense_pct` +2.5 · Hộ Thể Viên Quang (Circular Body Shield): `body_shield_pct` +3.0 · Chu Lưu Tương Tế (Flowing Equilibrium): `resist_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Ceaseless Circular Parry (Viên Chuyển Bất Tức).** When you block an attack, restore 2% max health and gain +10% block rating for 3 s (once per 1.8 s).
  - Minor: Rounded Guard (Thủ Thế Viên Dung). +10% body shield.
  - Minor: Unshaken Center (Bất Động Tâm). +10% all resistance.

### 4. Tá Lực Đả Lực (Borrowed Force)
- **Small:** `block_rating` +1.5 · `resist_pct` +1.5
- **Stat notables:** Dẫn Lực Quy Không (Lead Force to Emptiness): `block_rating` +3.0 · Phản Chấn Địch Kình (Turn the Blow Back): `attack_pct` +2.5 · Tá Thế Thành Công (Seize the Momentum): `dao_tam` +2.0, `block_rating` +1.5
- **Effects:**
  - **Major: Redirect Borrowed Force (Tá Lực Đả Lực).** When hit by a heavy attack or foe art, reflect 25% of the damage back and gain 2 Taiji Momentum stacks (once per 1.5 s).
  - Minor: Deflect Aside (Dẫn Lạc). Gain +10% return damage on blocked hits.
  - Minor: Yielding Step (Thối Bộ Hóa Giải). +10% defense.

### 5. Vô Cực Sinh (Limitless Origin)
- **Small:** `dao_tam` +1.5 · `defense_pct` +1.5
- **Stat notables:** Vô Cực Nhi Thái Cực (From Limitless to Taiji): `dao_tam` +2.5 · Tâm Tĩnh Khí Hòa (Calm Heart, Even Breath): `resist_pct` +2.5 · Âm Dương Điều Hòa (Harmonized Breath): `body_shield_pct` +1.5, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Limitless Center Recovery (Vô Cực Quy Tông).** Every 5 pulses, if you hold at least 2 Taiji Momentum stacks, cleanse 1 debuff and gain a 4% max health shield.
  - Minor: Taiji Still Mind (Tĩnh Tâm). +8% status resistance.
  - Minor: Balanced Practice (Điều Hòa Tu Hành). +10% seclusion recovery efficiency.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Yin-Yang Mutual Aid (Âm Dương Tương Tế)** | keystone | Every block grants +12% evade for 3 s, and every evade grants +15% block rating for 3 s | Your art speed is reduced by 10% | Tả Nhu |
| **Four Taels Move a Thousand Catties (Tứ Lượng Bạt Thiên Cân)** | keystone | When you block or evade a foe's art, immediately fire a free counter strike (`c_trig` 0.55) and apply Sundered for 3 s (once per 2 s) | Your critical chance is reduced by 10% | Tá Lực Đả Lực |
| **Supreme Ultimate Harmony (Thái Cực Viên Dung)** | keystone | Taiji Momentum stacks cap at 10; each stack grants +2% defense and +2% attack, and Hard-Force Counter deals +45% damage | You cannot gain opening haste at combat start | Hữu Cương |

## Rivalries & Synergies

- **Rival:** `tinh_tu` (*Meteor Fall from the Firmament*) vs `thai_cuc` (*Four Taels Move a Thousand Catties*) — overwhelming celestial bombardment vs circular borrowed-force parrying.
- **Synergies:** Pairs seamlessly with block-counter, evade-block, and body-shield sustain builds.

## World Trial

- **`ev_dao_trial_thai_cuc`** (`on_fight_end` at `sect`, `city`, `ruin`): A crystal pool fed by warm and cold springs forming twin interlocking vortices. Offers Glimpse (`thai_cuc`), Resonance (+1 tree point), Dao Slip (`thai_cuc`), or a quiet departure.
