# 225 · Bích Thủy Đạo · *Bích Thủy Minh Kính* (Way of Jade Mirror Water)

> **Category:** `defense` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_bich_thuy`
> **Road:** Bích Thủy Lộ (`block_rating` +2.5)
> **Theme stats:** `block_rating`, `evade_pct`, `resist_pct`, `linh_luc_pct`, `linh_luc_regen_pct`, `healing_pct`, `ward_efficiency_pct`, `defense_pct`

## Build directions

1. **Crit-Blunting Mirror.** Cap incoming enemy critical multipliers at 120% while converting blocks and crits taken into linh lực.
2. **Water Counter-Splash.** Trigger water-element counter waves and Drowned stacks on every block or evade.
3. **Still-Sea Reserve.** Stay above 60% linh lực to maintain massive all-resistance and block-rating bonuses.

## Facets

### 1. Minh Kính (Jade Mirror)
- **Small:** `block_rating` +1.5 · `resist_pct` +1.5
- **Stat notables:** Mặt Gương Phẳng (Still Mirror): `block_rating` +2.5 · Ánh Bích (Jade Reflection): `resist_pct` +2.5 · Gương Nước (Water Mirror): `block_rating` +1.5, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Jade Mirror Parry (Bích Kính Triệt Bạo).** When you block, gain +15% damage dampening for 2 s and restore 2.5% max linh lực (once per 2 s).
  - Minor: Calm Surface (Mặt Nước Tĩnh). +12 block rating.
  - Minor: Blunt Edge (Phản Bạo). +8% all resistances.

### 2. Nhu Thủy (Soft Water)
- **Small:** `evade_pct` +1.5 · `block_rating` +1.5
- **Stat notables:** Nhu Khắc Cương (Soft Overcomes Hard): `block_rating` +2.5 · Lướt Sóng (Skim the Wave): `evade_pct` +2.5 · Nước Chảy (Flowing Guard): `evade_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Soft-Water Deflection (Nhu Thủy Hóa Kình).** Every time you block or evade, heal 2% of your max health and gain 1 Water buff stack (once per 2.5 s).
  - Minor: Supple Current (Nước Mềm). +5% evade.
  - Minor: Redirect Force (Dẫn Lực). +8% damage dampening.

### 3. Hồi Lan (Rippling Splash)
- **Small:** `linh_luc_pct` +1.5 · `block_rating` +1.5
- **Stat notables:** Sóng Vỗ Ngược (Backwash Ripple): `linh_luc_pct` +2.5 · Bọt Bích (Jade Spray): `block_rating` +2.0, `evade_pct` +1.0 · Thủy Vận (Water Carry): `linh_luc_pct` +1.5, `linh_luc_regen_pct` +1.5
- **Effects:**
  - **Major: Rippling Qi Splash (Hồi Lan Phản Tiêu).** When you block, splash 25% return damage and inflict 1 Drowned stack for 3 s (once per 1.5 s).
  - Minor: Light Ripple (Sóng Nhỏ). When hit, restore 1.5% max linh lực (once per 2 s).
  - Minor: Water Surge (Thủy Kình). +10% ward efficiency.

### 4. Thanh Lưu (Clear Current)
- **Small:** `linh_luc_regen_pct` +1.5 · `healing_pct` +1.5
- **Stat notables:** Suối Trong (Clear Spring): `linh_luc_regen_pct` +2.5 · Rửa Bụi (Wash the Dust): `healing_pct` +2.5 · Dòng Mát (Cool Stream): `linh_luc_regen_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Clear-Current Cleanse (Thanh Lưu Tẩy Trần).** Every 2 blocks, cleanse 1 debuff and gain +10% healing for 4 s.
  - Minor: Undercurrent (Mạch Nước Ngầm). +12% linh lực regeneration.
  - Minor: Purify Stream (Lọc Độc). +10% healing.

### 5. Tĩnh Hải (Still Sea)
- **Small:** `defense_pct` +1.5 · `linh_luc_pct` +1.5
- **Stat notables:** Biển Lặng (Calm Sea): `defense_pct` +2.5 · Biển Sâu (Deep Basin): `linh_luc_pct` +2.5 · Triều Đều (Steady Tide): `defense_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Still-Sea Guard (Tĩnh Hải Ngưng Ba).** While above 50% linh lực, gain +12% tick block and +12% all resistances.
  - Minor: Deep Water (Nước Sâu). +12% tick block.
  - Minor: Still-Water Meditation (Tịnh Thủy Dưỡng Tâm). +3% cultivation speed near water.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Jade Mirror Crit-Blunt (Bích Thủy Minh Kính Ấn)** | keystone | Incoming critical hits have their crit multiplier capped at 120% and restore 4% of your max linh lực (once per 1.5 s) | Your own critical damage is reduced by 20% | Minh Kính |
| **Flowing Water Counter-Splash (Bích Lan Phản Chiếu)** | keystone | Every block or evade splashes a water wave (`c_trig` 0.40, once per 1 s) and grants 1 Water buff stack | Reduces basic attack damage by 10% | Hồi Lan |
| **Still Jade Sea (Vạn Trượng Tĩnh Hải)** | keystone | While above 60% linh lực, gain +20% all resistances and +25 block rating | Linh lực arts cost +8% more | Tĩnh Hải |

## Rivalries & Synergies

- **Rival:** `bich_thuy` (*Jade Mirror Crit-Blunt*) vs `ren` (*Quenched Anvil Sever*) — crit-blunting mirror water vs crit-forging anvil.
- **Synergies:** Pairs naturally with Water-elemental arts and high-linh lực regeneration setups.

## World Trial

- **`ev_dao_trial_bich_thuy`** (`on_fight_end` at `river`, `lake`, `valley`): A mirror-still jade pool where ripples dissolve all force. Offers Glimpse (`bich_thuy`), Resonance (+1 tree point), Dao Slip (`bich_thuy`), or a quiet departure.
