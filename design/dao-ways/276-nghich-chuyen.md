# 276 · Nghịch Chuyển Đạo · *Đảo Nghịch Càn Khôn* (Way of Reversal)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_nghich_chuyen`
> **Road:** Nghịch Chuyển Lộ (`status_resist_pct` +2.0)
> **Theme stats:** `status_resist_pct`, `resist_pct`, `evade_pct`, `healing_pct`, `soul_res_pct`, `attack_pct`, `defense_pct`, `art_speed_pct`

## Build directions

1. **Affliction Transfer.** Periodically push your own debuffs onto the foe via `move_own_debuffs` and scale damage with the debuffs they carry.
2. **Poison-to-Medicine Sustain.** Convert incoming tick damage into healing (`tick_to_heal`) and reflect curses and soul damage back at the caster.
3. **Low-HP Reversal.** Turn peril into momentum with below-50% attack/evade surges and a once-per-fight fate-inverting `refuse_down`.

## Facets

### 1. Phản Chiếu (Mirror Turn)
- **Small:** `status_resist_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Gương Trả Bóng (Mirror Returns): `status_resist_pct` +2.5 · Đổi Chiều Khí (Reverse the Current): `resist_pct` +2.5 · Thân Gương (Mirrored Body): `defense_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Transfer the Affliction (Di Hoa Tiếp Mộc).** Every 6 s, if you carry 2+ debuffs, move 1 of your debuffs onto the foe and heal 4% of max health.
  - Minor: Deflect Curse (Đẩy Bất Lợi). +10% status resistance.
  - Minor: Calm Inversion (Tĩnh Tâm Đảo Khí). +10% all resistances.

### 2. Đảo Ngược (Invert Surge)
- **Small:** `attack_pct` +1.5 · `evade_pct` +1.0
- **Stat notables:** Họa Thành Phúc (Turn Bane to Boon): `attack_pct` +2.5 · Né Để Phản (Slip and Invert): `evade_pct` +2.5 · Nghịch Thế (Reverse Momentum): `art_speed_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Reversal Counter (Nghịch Mệnh Phản Kích).** When you are hit while below 50% health, gain +15% attack and +10% evade for 4 s (once per 3 s).
  - Minor: Turn Peril (Chuyển Nguy Thành An). +6% evade.
  - Minor: Counter-Current (Nghịch Khí). +10% attack power.

### 3. Hoán Hồn (Soul Inversion)
- **Small:** `soul_res_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Trả Nguyền (Return the Hex): `soul_res_pct` +2.5 · Đổi Vị Hồn (Swap Soul-Weight): `resist_pct` +2.5 · Tâm Gương (Soul Mirror): `status_resist_pct` +1.5, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Curse Inversion (Nghịch Chuyển Chú Nguyền).** Reflect 30% of curse applications and +20% of soul damage back onto the attacker.
  - Minor: Reflected Soul (Hồn Gương). +12% soul resistance.
  - Minor: Untainted Reflection (Tâm Bất Nhiễm). +10% heart demon resistance.

### 4. Biến Trị (Healing Inversion)
- **Small:** `healing_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Độc Thành Dược (Turn Poison to Medicine): `healing_pct` +2.5 · Hồi Sinh Nghịch Thế (Inverse Mending): `defense_pct` +2.5 · Lưu Chuyển Sinh Tử (Life-Death Turn): `healing_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Poison to Medicine (Độc Hóa Linh Đan).** Convert 35% of tick damage you take into healing instead, and restore 2% health whenever you cleanse a debuff.
  - Minor: Neutralize Venom (Hóa Giải Độc Tính). +10% pill effectiveness.
  - Minor: Inverse Vitality (Dưỡng Sinh Nghịch). +10% healing effectiveness.

### 5. Càn Khôn (Heaven-Earth Flip)
- **Small:** `art_speed_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Xoay Chuyển Thế Cục (Turn the Tide): `art_speed_pct` +2.5 · Bàn Tay Lật Trời (Heaven-Flipping Palm): `defense_pct` +2.5 · Đảo Cực (Polar Flip): `attack_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Polar Inversion (Đảo Cực Càn Khôn).** When the foe gains a buff, steal the initiative: gain +15% art speed for 4 s and fire a free strike (`c_trig` 0.25, once per 3 s).
  - Minor: Swift Reversal (Lật Thế Nhanh). +8% art speed.
  - Minor: Poise in Chaos (Đứng Vững Trong Loạn). +8% defense.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ten Thousand Ills Returned (Vạn Ách Quy Nguyên)** | keystone | Every 4 s, move up to 2 of your debuffs onto the foe and deal +10% more damage per debuff on the foe | Your own debuff duration resistance is reduced by 15% | Phản Chiếu |
| **Inverted Mirror of Heaven (Âm Dương Đảo Ảnh)** | keystone | Reflect 50% of curse applications and 35% of soul damage back to the attacker | Your physical defense is reduced by 12% | Hoán Hồn |
| **Defy and Invert Fate (Nghịch Thiên Cải Mệnh)** | keystone | When you would drop below 25% health, refuse defeat once per fight, move all your debuffs to the foe, and heal 20% health | Your max health is reduced by 10% | Càn Khôn |

## Rivalries & Synergies

- **Rival:** `nghich_chuyen` (*Ten Thousand Ills Returned*) vs `phong_an` (*Threefold Absolute Seal*) — reflecting and transferring afflictions vs sealing every meridian shut.
- **Synergies:** Strong counter-pick against DoT, curse, and soul-damage builds.

## World Trial

- **`ev_dao_trial_nghich_chuyen`** (`on_discover` at `river`, `mountain`, `ruin`): A clear spring flowing upward along a cliff with day and night inverted in its reflection. Offers Glimpse (`nghich_chuyen`), Resonance (+1 tree point), Dao Slip (`nghich_chuyen`), or a quiet departure.
