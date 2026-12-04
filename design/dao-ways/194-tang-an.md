# 194 · Tàng Ẩn Đạo · *Ẩn Ảnh Vô Tung* (Way of Deep Concealment)

> **Category:** `defense` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_tang_an`
> **Road:** Ẩn Ảnh Lộ (`evade_pct` +2.0)
> **Theme stats:** `evade_pct`, `stealth`, `crit_chance_pct`, `escape_pct`, `basic_speed_pct`, `accuracy_pct`, `resist_pct`, `pierce_pct`

## Build directions

1. **Veiled Ambush.** Open fights Veiled and refresh Veiled periodically to guarantee devastating crits and Off Guard debuffs.
2. **Evasive Counter-Tempo.** Evade incoming strikes to apply Fogged, restore linh lực, heal, and trigger free ambush hits.
3. **Cicada Escape.** Slip out of danger below 50% health with Veiled cleansing and high escape reliability.

## Facets

### 1. Ẩn Tích (Concealing the Trace)
- **Small:** `evade_pct` +1.5 · `stealth` +1.0
- **Stat notables:** Thu Khí (Hide the Breath): `stealth` +2.5 · Lẩn Bóng (Slip the Gaze): `evade_pct` +2.5 · Tàng Hình (Veiled Stance): `evade_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Veiled Opening (Khởi Màn Ẩn Tích).** At fight start, gain Veiled for 4 s and +18% evade for the first 6 s.
  - Minor: Masked Presence (Che Dấu). +6% evade.
  - Minor: Silent Step (Bước Nhẹ). +10% stealth.

### 2. Minh Vụ (Veiled Mist)
- **Small:** `evade_pct` +1.5 · `resist_pct` +1.0
- **Stat notables:** Sương Che (Mist Curtain): `evade_pct` +2.5 · Ẩn Thân (Shroud of Dusk): `resist_pct` +2.5 · Mờ Ảnh (Blurred Outline): `evade_pct` +1.5, `escape_pct` +1.5
- **Effects:**
  - **Major: Dusk-Mist Concealment (Mê Vụ Tàng Thân).** When you evade an attack, apply 1 Fogged stack to the foe for 3 s and restore 2% max linh lực (once per 1.5 s).
  - Minor: Slip Aside (Lách Đòn). +8% evade while above 50% health.
  - Minor: Deep Dusk (Đêm Sâu). While traveling, concealment lowers encounter danger (+10% escape chance).

### 3. Thoát Ảnh (Slipping the Shadow)
- **Small:** `escape_pct` +1.5 · `basic_speed_pct` +1.0
- **Stat notables:** Kim Thiền (Cicada Shedding): `escape_pct` +2.5 · Thoát Thân (Shadow Slip): `evade_pct` +2.5 · Tật Thoát (Swift Retreat): `basic_speed_pct` +1.5, `escape_pct` +1.5
- **Effects:**
  - **Major: Cicada Shadow Slip (Kim Thiền Thoát Xác).** When struck below 50% health, gain Veiled for 3 s and cleanse 1 Snared or Bound stack (once per 8 s).
  - Minor: Vanishing Step (Biến Mất). +12% escape chance.
  - Minor: Shadow Recovery (Hồi Hơi Trong Bóng). While Veiled, heal 2% max health per second.

### 4. Ám Kích (Shadow Ambush)
- **Small:** `crit_chance_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Đánh Lén (Ambush Strike): `crit_chance_pct` +2.0 · Xuyên Ảnh (Shadow Pierce): `pierce_pct` +2.5 · Chuẩn Xác (Keen Sight): `accuracy_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Shadow-Veil Ambush (Tàng Phong Ám Kích).** Hits landed while Veiled gain +25% crit chance and apply 1 Off Guard stack for 3 s.
  - Minor: Hidden Edge (Mũi Nhọn Kín). +8% pierce.
  - Minor: Aim at the Seam (Nhắm Yếu). +10% accuracy.

### 5. Vô Hình (Formless Concealment)
- **Small:** `stealth` +1.5 · `accuracy_pct` +1.0
- **Stat notables:** Không Dấu (Traceless): `stealth` +2.5 · Vô Ảnh (No Shadow): `evade_pct` +2.5 · Tĩnh Mịch (Still Night): `basic_speed_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Formless Stillness (Vô Hình Chi Cảnh).** Every 3 evaded attacks grant 1 Shadow stack (cap 4); each stack gives +5% crit damage and +3% evade.
  - Minor: Merge with Night (Hòa Vào Đêm). +6% basic speed.
  - Minor: Hidden Aura (Thu Liễm Khí Tức). In Secret Domains, concealed steps help you slip past traps (+10% stealth).

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Cloak of Starless Night (Vô Tinh Dạ Mạc)** | keystone | Every 6 s, automatically gain Veiled for 2.5 s; while Veiled, gain +20% evade and +15% resistance | Your block rating is reduced by 25% | Ẩn Tích |
| **First Strike from the Void (Ẩn Ảnh Nhất Kích)** | keystone | Your first hit out of Veiled is a guaranteed crit dealing +40% damage and +20% pierce | Landing a crit immediately ends Veiled | Ám Kích |
| **Vanishing Breath (Tức Ảnh Vô Tung)** | keystone | Evading an attack triggers a free ambush hit (`c_trig` 0.35, once per 1.5 s) and restores 3% max health | Your max health is reduced by 10% | Vô Hình |

## Rivalries & Synergies

- **Rivals:** `tang_an` (*First Strike from the Void*) vs `phan_xa` (*True Mirror of Karma*) and `cuong_vong` (*Crown of Sacred Madness*).
- **Synergies:** Pairs naturally with Fogged/Blinded debuffers (`bien_huyen`) and fast crit-arm Ways (`cham_needle`).

## World Trial

- **`ev_dao_trial_tang_an`** (`on_secret_realm` at `forest`, `cave`, `ruin`): An ownerless silhouette standing against a dark cliffside that dissolves into mist at a glance. Offers Glimpse (`tang_an`), Resonance (+1 tree point), Dao Slip (`tang_an`), or a quiet departure.
