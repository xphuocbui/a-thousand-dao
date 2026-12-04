# 285 · Hư Vô Đạo · *Vạn Pháp Quy Không* (Way of Void & Annihilation)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_hu_vo`
> **Road:** Quy Không Lộ (`resist_pen_pct` +2.0)
> **Theme stats:** `resist_pen_pct`, `soul_res_pct`, `stealth`, `evade_pct`, `linh_luc_pct`, `status_resist_pct`, `x_soul`, `dao_tam`

## Build directions

1. **Quench Momentum.** Shut down enemy on-hit triggers (`immune_foe_on_hit`) and strip buffs on crits and enemy arts.
2. **Drain to Zero.** Burn foe linh lực on hit while applying `Stagnation` stacks and delaying foe timers.
3. **Formless Evasion.** Layer `evade_pct`, `soul_res_pct`, and `dampen_taken` to starve high-intensity opponents.

## Facets

### 1. Tịch Diệt (Silent Extinction)
- **Small:** `resist_pen_pct` +1.5 · `evade_pct` +1.0
- **Stat notables:** Dập Tắt Ngọn Lửa (Quench the Flame): `resist_pen_pct` +2.5 · Lẩn Vào Hư Vô (Fade to Nothing): `evade_pct` +2.5 · Tịch Lặng Tuyệt Đối (Dead Stillness): `resist_pen_pct` +1.5, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Quench Momentum (Tịch Diệt Phong Mang).** When you land a critical hit, delay the foe's next timer by 0.5 s (once per 2.5 s).
  - Minor: Void Pierce (Xuyên Hư). +10% resist penetration.
  - Minor: Void Drift (Tránh Hư). +6% evade.

### 2. Thoát Tục (Severing Intensity)
- **Small:** `stealth` +1.5 · `soul_res_pct` +1.0
- **Stat notables:** Ẩn Tung Hư Không (Step Into Void): `stealth` +2.0 · Hồn Bất Động (Hollow Soul): `soul_res_pct` +2.5 · Thoát Ly Chiến Cuộc (Detached Form): `evade_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Sever the Clamor (Thoát Tục Tiêu Thanh).** Gain +14% soul resistance and +10% damage dampening against foe arts.
  - Minor: Shadowless (Vô Ảnh). +6% evade.
  - Minor: Hollow Guard (Tĩnh Hồn). +10% soul resistance.

### 3. Khô Kiệt (Void Exhaustion)
- **Small:** `linh_luc_pct` +1.5 · `x_soul` +1.0
- **Stat notables:** Hố Đen Hút Khí (Void Sink): `linh_luc_pct` +2.5 · Thấu Hồn Hư Vô (Soul Annihilation): `x_soul` +2.0 · Cạn Kiệt Linh Mạch (Dry the Vein): `linh_luc_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Void Drains Spirit (Hư Vô Hút Linh).** Your hits burn 2.5% of the foe's linh lực (once per 1.5 s).
  - Minor: Void Soul Pressure (Áp Chế Thần Hồn). +8% extra soul damage.
  - Minor: Deep Hollow (Khoảng Không Sâu). +10% resist penetration.

### 4. Vô Hình (Formless Void)
- **Small:** `evade_pct` +1.5 · `status_resist_pct` +1.0
- **Stat notables:** Không Tướng (No Form): `evade_pct` +2.5 · Không Vết (No Trace): `status_resist_pct` +2.5 · Hư Tâm (Empty Mind): `dao_tam` +1.5, `stealth` +1.5
- **Effects:**
  - **Major: Formless and Untouched (Vô Hình Vô Tướng).** Every 4 pulses, gain +15% evade for 3 s.
  - Minor: Void Untouched (Không Dính Trần). +10% status resistance.
  - Minor: Void Seclusion (Ẩn Mình Giữa Hư Không). Gain +10% stealth during travel and escape.

### 5. Quy Không (Return to Zero)
- **Small:** `dao_tam` +1.5 · `resist_pen_pct` +1.0
- **Stat notables:** Tâm Quy Hư Vô (Mind of Zero): `dao_tam` +2.0 · Xóa Bỏ Pháp Tắc (Erase the Law): `resist_pen_pct` +2.5 · Vạn Pháp Thành Không (All Laws Null): `soul_res_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: All Laws Return to Zero (Vạn Pháp Quy Không).** Your arts apply 1 Stagnation stack for 4 s (once per 2 s).
  - Minor: Zero Heart (Tịch Tâm). +10% timer resistance.
  - Minor: Void Pulse (Hư Không Chấn). +8% soul resistance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Void-Quench Extinguish (Diệt Hỏa Quy Hư)** | keystone | Your hits prevent foe on-hit gains and strip 1 buff on crit (once per 3 s) | You also cannot trigger on-hit gains | Tịch Diệt |
| **Drain to Zero (Hút Cạn Linh Triều)** | keystone | Your hits burn 3% of the foe's linh lực and apply 1 Stagnation stack (once per 1.5 s) | Your healing is reduced by 15% | Khô Kiệt |
| **Zero-Point Stillness (Quy Không Vô Tướng)** | keystone | When the foe fires an art, strip 1 buff from them (once per 3 s) and reduce incoming damage by 12% | Your crit chance is reduced by 15% | Quy Không |

## Rivalries & Synergies

- **Rival:** `hu_vo` (*Void-Quench Extinguish*) vs `khoi_nguyen` (*Dawn of the First Breath*) — absolute zero negation vs primordial opening surge.
- **Synergies:** Counters ramp-up, on-hit, and linh lực-intensive enemy archetypes.

## World Trial

- **`ev_dao_trial_hu_vo`** (`on_discover` at `ruin`, `secret_realm`, `wild`): A silent fissure in midair where sound, light, and stray qi are quenched to zero. Offers Glimpse (`hu_vo`), Resonance (+1 tree point), Dao Slip (`hu_vo`), or a quiet departure.
