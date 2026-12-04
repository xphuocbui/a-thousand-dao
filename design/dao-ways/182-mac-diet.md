# 182 · Mặc Diệt Đạo · *Vô Thanh Tịch Diệt* (Way of Quiet Obliteration)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_mac_diet`
> **Road:** Tịch Diệt Lộ (`resist_pen_pct` +2.0)
> **Theme stats:** `resist_pen_pct`, `pierce_pct`, `status_duration_pct`, `timer_resist_pct`, `soul_res_pct`, `stealth`, `evade_pct`, `x_soul`

## Build directions

1. **Ward & Buff Erasure.** Sweep enemy wards, apply Leaking Ward and Eroded, and strip buffs every 3–4 hits.
2. **Timeless Void.** Stack timer resistance and clip enemy buff durations while slipping under a soundless Veil.
3. **Primordial Nothingness.** Once enemy wards and buffs are erased, deal +28% more damage and amplified soul damage.

## Facets

### 1. Tiêu Tán (Silent Erasure)
- **Small:** `resist_pen_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Xóa Dấu (Erase the Trace): `resist_pen_pct` +2.5 · Rã Tráo (Dissolve the Ward): `pierce_pct` +2.5 · Không Lưu Vết (Traceless): `resist_pen_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Hand of Silent Erasure (Mặc Diệt Chi Thủ).** Every 4 hits, strip 1 buff from the foe and apply 1 Leaking Ward stack for 4 s.
  - Minor: Ward Leak (Rò Rỉ). +10% ward bypass.
  - Minor: Silent Penetration (Xuyên Vô Thanh). +10% resist penetration.

### 2. Hư Vô (Return to Nothing)
- **Small:** `status_duration_pct` +1.5 · `x_soul` +1.5
- **Stat notables:** Khô Héo (Quiet Wither): `status_duration_pct` +2.5 · Mòn Dần (Slow Erosion): `x_soul` +2.5 · Hư Hóa (Fade to Void): `resist_pen_pct` +1.5, `status_duration_pct` +1.5
- **Effects:**
  - **Major: All Forms Fade (Vạn Vật Quy Hư).** Your hits apply 1 Eroded stack for 4 s (once per 2 s); foes with Eroded take +12% more damage.
  - Minor: Lingering Void (Kéo Dài Hư). +12% status duration.
  - Minor: Steady Decay (Mài Mòn). +10% pierce.

### 3. Vô Thanh (Soundless Shadow)
- **Small:** `stealth` +2.0 · `evade_pct` +1.5
- **Stat notables:** Bước Không Tiếng (Soundless Step): `stealth` +3.0 · Né Trong Bóng (Slip the Edge): `evade_pct` +2.5 · Tàng Hình (Veiled Presence): `stealth` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Soundless Veil (Vô Thanh Ảnh Tán).** At fight start and every 10 s, become Veiled for 3 s and gain +10% evade.
  - Minor: Hidden Trace (Ẩn Tích). +10 stealth.
  - Minor: Quiet Dodge (Lách Đòn). +5% evade.

### 4. Diệt Thời (Erase Timers)
- **Small:** `timer_resist_pct` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Ngắt Nhịp (Cut the Pulse): `timer_resist_pct` +2.5 · Tĩnh Hồn (Still Soul): `soul_res_pct` +2.5 · Tước Thời (Clip the Clock): `timer_resist_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Erase the Clock (Diệt Thời Tịch Tĩnh).** Gain +20% timer resistance; every 6 s, clip 1 s from enemy buff durations (once per 6 s).
  - Minor: Time-Immune (Kháng Thời). +10% timer resistance.
  - Minor: Quiet Soul (Hồn Tĩnh). +10% soul resistance.

### 5. Bản Nguyên (Primordial Void)
- **Small:** `x_soul` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Chạm Bản Nguyên (Touch the Origin): `x_soul` +2.5 · Bất Nhiễm (Untouched): `soul_res_pct` +2.5 · Quy Tịch (Return to Stillness): `x_soul` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Primordial Stillness (Bản Nguyên Tịch Diệt).** Gain +15% soul damage bonus and +12% resist penetration while Veiled or when the foe has 0 wards.
  - Minor: Origin Sight (Thấu Nguyên). +10% soul damage bonus.
  - Minor: Traceless Mind (Tâm Không Vết). Reduce post-fight heart demon buildup by 15%.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Quiet Obliteration of All Forms (Mặc Diệt Vạn Tượng)** | keystone | Your hits sweep enemy wards (+35% ward bypass) and strip 1 buff every 3rd hit (once per 2.5 s) | Your own maximum ward shield is reduced by 25% | Tiêu Tán |
| **Timeless Void Erasure (Vô Thời Tịch Diệt)** | keystone | You are immune to enemy time-slow effects (+40% timer resistance) and enemy buffs expire 25% faster | Your own buff stacks expire 20% faster | Diệt Thời |
| **Primordial Nothingness (Quy Tịch Bản Nguyên)** | keystone | Against foes with no ward shield and no elemental buffs, deal +28% more damage | You deal 12% less direct physical damage | Bản Nguyên |

## Rivalries & Synergies

- **Rival:** `khe_pact` (*Immutable Dual Covenant*) vs `mac_diet` (*Quiet Obliteration of All Forms*) — binding reciprocal law vs quiet erasure of all forms and terms.
- **Synergies:** Pairs with soul-damage, stealth/evade, and anti-ward builds.

## World Trial

- **`ev_dao_trial_mac_diet`** (`on_arrive` at `ruin`, `secret_realm`, `wilds`): A waveless black mirror lake where even the wind loses its sound. Offers Glimpse (`mac_diet`), Resonance (+1 tree point), Dao Slip (`mac_diet`), or leaving quietly.
