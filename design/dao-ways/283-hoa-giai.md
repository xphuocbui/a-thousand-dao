# 283 · Hóa Giải Đạo · *Hòa Khí Tiêu Dung* (Way of Dissolution)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_hoa_giai`
> **Road:** Hóa Giải Lộ (`timer_resist_pct` +2.0)
> **Theme stats:** `timer_resist_pct`, `status_resist_pct`, `healing_pct`, `resist_pct`, `evade_pct`, `dao_tam`, `tam_ma_resist_pct`, `linh_luc_regen_pct`

## Build directions

1. **Peaceful Cleansing.** Periodically cleanse debuffs on pulses, evades, and incoming art hits while turning each cleanse into HP recovery.
2. **Timer Delay & Composure.** Stack `timer_resist_pct` and `status_resist_pct` while nudging the foe's countdown timers back.
3. **Damage Softening.** Dampen incoming art damage and dissolve hostile pressure without relying on aggressive burst.

## Facets

### 1. Tiêu Tán (Gentle Dispersal)
- **Small:** `timer_resist_pct` +1.5 · `status_resist_pct` +1.0
- **Stat notables:** Xua Tan Độc Khí (Dispel Miasma): `status_resist_pct` +2.5 · Trì Hoãn Hung Thế (Slow the Timer): `timer_resist_pct` +2.5 · Thanh Tẩy Nhẹ Nhàng (Soft Cleanse): `timer_resist_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Breeze Disperses Calamity (Thanh Phong Tán Ách).** Every 4 pulses, cleanse 1 debuff from yourself and delay the foe's next timer by 0.5 s.
  - Minor: Timer Ward (Kháng Thời Hạn). +12% timer resistance.
  - Minor: Status Calm (Kháng Trạng Thái). +10% status resistance.

### 2. Giải Kết (Untying the Knot)
- **Small:** `status_resist_pct` +1.5 · `healing_pct` +1.0
- **Stat notables:** Cởi Trói Kinh Mạch (Loosen the Bind): `status_resist_pct` +2.5 · Hồi Sinh Khí Mạch (Mend the Pulse): `healing_pct` +2.5 · Không Vướng Bận (Unbound): `evade_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Untie and Renew (Giải Kết Sinh Xuân).** Whenever you cleanse a debuff, heal 3.5% max HP (once per 2 s).
  - Minor: Gentle Unravel (Tháo Gỡ). +10% healing.
  - Minor: Slip Free (Thoát Thân). +6% evade.

### 3. Bình Hòa (Serene Equilibrium)
- **Small:** `resist_pct` +1.5 · `evade_pct` +1.0
- **Stat notables:** Hòa Dịu Sát Khí (Soften Hostility): `resist_pct` +2.5 · Nhẹ Tựa Lông Hồng (Feather Drift): `evade_pct` +2.5 · Bình Tâm Tĩnh Khí (Even Breath): `resist_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Serenity Softens Force (Bình Hòa Hóa Lực).** When you are hit by an art, gain +12% damage dampening for 3 s (once per 3 s).
  - Minor: Cushion Impact (Giảm Xung Kích). +8% resist.
  - Minor: Settle the Storm (Lắng Dịu). +8% linh lực regen.

### 4. Tĩnh Tâm (Stillness of Mind)
- **Small:** `dao_tam` +1.5 · `tam_ma_resist_pct` +1.0
- **Stat notables:** Đạo Tâm Bất Nhiễm (Unstained Heart): `dao_tam` +2.0 · Hóa Giải Tâm Ma (Dissolve Heart Demon): `tam_ma_resist_pct` +2.5 · Tâm An Vạn Sự An (Peaceful Mind): `dao_tam` +1.5, `timer_resist_pct` +1.5
- **Effects:**
  - **Major: Stillness Dissolves Demons (Tâm Tĩnh Ma Tiêu).** Gain +25% timer resistance and +20% status resistance while above 50% HP.
  - Minor: Clear Stray Thought (Trừ Tà Niệm). +12% status resistance.
  - Minor: Peaceful Seclusion (Tịnh Tâm Dưỡng Tính). Gain +10% seclusion recovery efficiency.

### 5. Quy Chân (Return to Simplicity)
- **Small:** `linh_luc_regen_pct` +1.5 · `timer_resist_pct` +1.0
- **Stat notables:** Phản Phác (Return to Simple): `linh_luc_regen_pct` +2.5 · Đạm Nhiên (Serene Detachment): `timer_resist_pct` +2.5 · Thong Dong (Unhurried): `evade_pct` +1.5, `linh_luc_regen_pct` +1.5
- **Effects:**
  - **Major: Return and Wash Dust (Quy Chân Tẩy Trần).** When you evade an attack, cleanse 1 debuff (once per 2 s).
  - Minor: Weightless (Nhẹ Nhàng). +8% evade.
  - Minor: Pure Current (Dòng Thanh Tịnh). +10% linh lực regen.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Peaceful Dissolution (Hòa Khí Tiêu Tai)** | keystone | Every 3 pulses, cleanse 2 debuffs from yourself and delay the foe's next timer by 0.8 s | Your crit chance is reduced by 15% | Tiêu Tán |
| **Untie All Knots (Giải Kết Vạn Nan)** | keystone | Gain +35% timer resistance and +25% status resistance; each cleanse heals 4% max HP | Your pierce is reduced by 15% | Giải Kết |
| **Still Water Dissolves Fire (Tĩnh Thủy Hóa Viêm)** | keystone | When hit by an art, cleanse 1 debuff and reduce incoming damage by 10% for 3 s | Your crit damage is reduced by 15% | Bình Hòa |

## Rivalries & Synergies

- **Rival:** `luan_ly` (*Unbroken Cadence*) vs `hoa_giai` (*Peaceful Dissolution*) — rigid rhythmic order vs gentle dissolution.
- **Synergies:** Strong counter-pick against DoT, curse, and timer-manipulation builds.

## World Trial

- **`ev_dao_trial_hoa_giai`** (`on_secret_realm` at `secret_realm`, `herb_valley`, `shrine`): A mirror-still lake where miasma and hostile winds dissolve into harmless mist. Offers Glimpse (`hoa_giai`), Resonance (+1 tree point), Dao Slip (`hoa_giai`), or a quiet departure.
