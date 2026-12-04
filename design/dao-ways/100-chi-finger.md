# 100 · Chỉ Đạo · *Điểm Huyệt Thấu Mạch* (Way of the Acupoint Finger)

- **Category:** `arms` · **Gating:** Open (`req: {}`)
- **Road:** Điểm Huyệt Lộ (`pierce_pct` +2.0)
- **Theme stats:** `pierce_pct`, `accuracy_pct`, `crit_chance_pct`, `crit_damage_pct`, `resist_pen_pct`, `attack_pct`, `art_speed_pct`, `status_duration_pct`

## Fantasy
Concentrate all qi into a single fingertip to pierce defenses, seal enemy meridians with `sealed_meridian`, disrupt their qi flow, and detonate vital acupoints on every fourth strike.

## Core Loop
1. Build `Acupoint Mark` (`chi_mark`, cap 5) on hits (`Condensed Finger Qi`) to trigger guaranteed crits.
2. Crits apply `sealed_meridian` (`One-Finger Acupoint`), which chains into `qi_disruption` and qi burn (`Seal Meridian, Sever Qi`).
3. Every 4th hit on a `sealed_meridian` target triggers `Vital Acupoint Burst`, dealing pierce bonus damage and restoring qi.

## Facet Breakdown

### 1. Điểm Huyệt (Acupoint Strike)
- **Small:** `pierce_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Nhận Đúng Huyệt (True Acupoint): accuracy ×2.5 · Đầu Ngón Xuyên Thấu (Piercing Fingertip): pierce ×2.5 · Kinh Mạch Rõ Ràng (Meridian Sight): accuracy +1.5, crit chance +1.5
- **Major — One-Finger Acupoint (Nhất Chỉ Điểm Huyệt):** Your crits apply `sealed_meridian` for 4 s, and you deal +20% more damage to `sealed_meridian` foes.
- **Minor — Touch the Meridian (Chạm Mạch):** +15% accuracy against `sealed_meridian` foes.
- **Minor — Meridian Lore (Y Lý Thông Kinh):** +8% alchemy success when brewing meridian pills.

### 2. Xuyên Tâm (Single-Point Pierce)
- **Small:** `pierce_pct` +1.5 · `resist_pen_pct` physical +1.5
- **Stat notables:** Tụ Lực Một Điểm (Single-Point Focus): pierce ×2.5 · Thấu Cốt Chỉ (Bone-Piercing Finger): physical pen ×2.5 · Đâm Thẳng Tâm Mạch (Heart-Line Thrust): pierce +1.5, crit damage +2.0
- **Major — Single-Point Pierce (Xuyên Tâm Nhất Chỉ):** Your `pierce` hits gain +20% penetration and +18% crit damage.
- **Minor — Needle-Tipped Finger (Đầu Chỉ Như Châm):** +12% pierce damage while above 60% health.
- **Minor — Point-Break (Phá Hộ Thể Điểm):** `pierce` hits bypass 15% of enemy defenses on crit.

### 3. Phong Mạch (Meridian Seal)
- **Small:** `status_duration_pct` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Khóa Mạch Lâu Hơn (Lingering Seal): status duration ×2.5 · Chặn Khí Lưu Thông (Halt Qi Flow): crit chance +2.0, physical pen +1.5 · Đoạn Mạch (Severed Pulse): status duration +1.5, pierce +1.5
- **Major — Seal Meridian, Sever Qi (Phong Mạch Đoạn Khí):** When you apply `sealed_meridian`, also apply `qi_disruption` for 3 s and burn 4% of the foe's qi (once per 3 s).
- **Minor — Blocked Meridian (Mạch Đóng Khí Tắc):** Deal +14% more damage to `qi_disruption` foes.
- **Minor — Extended Seal (Kéo Dài Phong Ấn):** +15% status duration while above 50% qi.

### 4. Ngưng Chỉ (Focused Finger)
- **Small:** `art_speed_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Xuất Chỉ Như Chớp (Flash Finger): art speed ×2.5 · Chỉ Kình Sắc Lẹm (Razor Focus): crit damage ×3.0 · Liên Chỉ (Rapid Finger): art speed +1.5, crit chance +1.5
- **Major — Condensed Finger Qi (Ngưng Chỉ Tụ Khí):** Each hit builds 1 Acupoint Mark (cap 5); at 5, your next hit consumes all Marks to always crit and deal +25% more damage.
- **Minor — Quick Finger Tempo (Nhịp Chỉ Nhanh):** Landing a crit grants +12% art speed for 3 s.
- **Minor — Steady Aim (Tĩnh Tâm Ngắm Huyệt):** +8% Dao heart mental steadiness.

### 5. Phá Khí (Qi-Point Burst)
- **Small:** `attack_pct` pierce +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Phá Huyệt Bạo Khí (Acupoint Rupture): pierce attack ×2.5 · Kích Nổ Linh Mạch (Meridian Detonation): crit damage ×3.0 · Xé Vỡ Đan Điền (Dantian Shock): pierce attack +1.5, physical pen +1.5
- **Major — Vital Acupoint Burst (Phá Huyệt Bạo Phát):** Every 4th hit on a `sealed_meridian` foe triggers a vital burst (70% power, `pierce`) and restores 3% qi.
- **Minor — Draw Residual Qi (Hấp Thụ Dư Khí):** +3% qi gained on crit.
- **Minor — Acupoint Detox (Điểm Huyệt Trừ Độc):** Landing a crit on a `sealed_meridian` foe cleanses 1 debuff on you (once per 6 s).

## Capstones
| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **One-Finger Meridian Seal (Nhất Chỉ Phong Mạch)** | keystone | Crits apply `sealed_meridian` and `qi_disruption`, +35% more damage to `sealed_meridian` foes | -20% ward power | Điểm Huyệt |
| **Needle-Point Penetration (Thấu Huyệt Xuyên Tâm)** | keystone | +35% pierce damage and +25% physical penetration on `pierce` hits | -20 block rating | Xuyên Tâm |
| **Nine-Acupoint Rupture (Cửu Huyệt Bạo Phá)** | keystone | Every 4th hit on a `sealed_meridian` foe triggers a vital burst (90% power) and burns 6% foe qi | -15% healing | Phá Khí |

## Rivalries & Synergies
- **Rival:** `One-Finger Meridian Seal` vs `No Escape from the Lash` (`tien_whip`).
- **Tags:** `Needle-Point Penetration` requires `pierce`.

## World Trial (`ev_dao_trial_chi_finger`)
- **Hook:** `on_breakthrough` (`sect`, `ruin`, `mountain`) — *Bức tượng đồng điểm huyệt sau cơn đột phá* (The Acupoint Bronze Figure After Breakthrough).
- **Choices:** Glimpse `chi_finger`, gain 1 tree point, scribe a `dao_slip`, or meditate to stabilize your realm.
