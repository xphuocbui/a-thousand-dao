# 098 · Tiên Đạo · *Linh Xà Trường Tiên* (Way of the Spirit Whip)

- **Category:** `arms` · **Gating:** Open (`req: {}`)
- **Road:** Linh Xà Lộ (`accuracy_pct` +2.0)
- **Theme stats:** `accuracy_pct`, `attack_pct`, `status_duration_pct`, `art_speed_pct`, `evade_pct`, `artifact_attack_pct`, `crit_chance_pct`, `basic_speed_pct`

## Fantasy
Snap a long spirit lash that coils around ankles and wrists—layering `snared`, `hooked`, and `bound` while punishing any foe foolish enough to try evading.

## Core Loop
1. Apply `snared` on hits and `hooked` on crits (`Serpent's Snare`).
2. When both are active, fire a weapon art (`Nine-Section Binding`) to lock the target in `bound` and amplify damage.
3. If an enemy evades, `Punish Every Evade` automatically whips back with a free hit and reapplies `snared`.

## Facet Breakdown

### 1. Trường Tiên (Long Lash)
- **Small:** `attack_pct` weapon +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Quất Xa (Distant Snap): weapon ×2.5 · Đầu Tiên Chính Xác (Pinpoint Tip): accuracy ×2.5 · Bóng Tiên Xoáy (Whirling Lash): art speed +1.5, weapon +1.5
- **Major — Air-Cracking Long Lash (Trường Tiên Phá Không):** Gain +20% accuracy and deal +18% more damage against `snared` foes.
- **Minor — Wind-Snapping Tip (Đầu Tiên Xé Gió):** At fight start, gain +20% crit chance for 5 s.
- **Minor — Beast-Taming Crack (Thu Phục Linh Thú):** +8% spirit beast taming chance.

### 2. Câu Triền (Hook & Snare)
- **Small:** `status_duration_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Móc Câu Khóa Chân (Ankle Hook): status duration ×2.5 · Siết Vòng Tiên (Tightening Coil): accuracy +2.0, weapon +1.5 · Kéo Lệch Trọng Tâm (Off-Balance Pull): status duration +1.5, crit chance +1.5
- **Major — Serpent's Snare (Linh Xà Triền Thân):** Weapon hits apply `snared` for 4 s (once per 2 s); crits also apply `hooked` for 3 s.
- **Minor — Yank the Rhythm (Kéo Đứt Nhịp):** Applying `snared` grants +10% art speed for 3 s.
- **Minor — Hook the Gap (Móc Vào Khe Hở):** +12% physical penetration against `hooked` foes.

### 3. Phong Thúc (Binding Coil)
- **Small:** `artifact_attack_pct` weapon +1.5 · `status_duration_pct` +1.5
- **Stat notables:** Chín Vòng Khóa Thân (Nine-Coil Bind): status duration ×2.5 · Linh Tiên Đúc Kín (Woven Lash): weapon artifact attack ×2.5 · Trói Chặt Thân Pháp (Bind the Footwork): status duration +1.5, evade +1.5
- **Major — Nine-Section Binding (Cửu Tiết Phong Thúc):** When a foe has both `snared` and `hooked`, your next weapon art applies `bound` for 3 s and deals +22% more damage.
- **Minor — Tighten the Noose (Siết Chặt Vòng Vây):** Deal +15% more damage against `bound` foes.
- **Minor — No Slipping Away (Khó Thoát Khỏi Tiên):** +15% status duration on your control marks.

### 4. Truy Ảnh (Evade Punisher)
- **Small:** `art_speed_pct` +1.5 · `basic_speed_pct` +1.5
- **Stat notables:** Đuổi Theo Bóng (Chase the Afterimage): basic speed ×2.5 · Quất Ngược Chiều (Back-Crack): art speed ×2.5 · Né Không Thoát (No Dodge Escapes): accuracy +2.0, crit chance +1.5
- **Major — Punish Every Evade (Né Đâu Cho Thoát):** Whenever your attack is evaded, immediately lash back with a free weapon hit (75% power) and apply `snared` for 3 s.
- **Minor — Read the Sidestep (Đoán Hướng Né):** After an attack is evaded, gain +25% accuracy for 4 s.
- **Minor — Whip-Crack Tempo (Tiên Tốc Như Điện):** +8% basic speed while the foe is `snared`.

### 5. Linh Xà (Spirit Serpent)
- **Small:** `evade_pct` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Thân Pháp Linh Xà (Serpent Step): evade ×2.5 · Đầu Xà Mổ Điểm (Viper Strike): crit chance ×2.5 · Uốn Lượn Tự Nhiên (Fluid Coil): evade +1.5, art speed +1.5
- **Major — Spirit Serpent Strikes (Linh Xà Xuất Động):** Evading an attack grants +18% crit chance and +15% more damage for 3 s.
- **Minor — Whirling Lash Veil (Tiên Ảnh Hộ Thân):** +10% evade in combat.
- **Minor — Winding Trail (Lối Đi Quanh Co):** +8% escape chance in world encounters.

## Capstones
| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **No Escape from the Lash (Thiên La Địa Võng)** | keystone | When a foe evades your attack, lash them (85% power) and apply `bound` for 2.5 s | -15 block rating | Truy Ảnh |
| **Serpent's Shackling Coil (Linh Xà Tỏa Mạch)** | keystone | Every 2nd weapon art applies `snared` and `hooked`, +25% more damage vs `bound` foes | -20% ward power | Phong Thúc |
| **Nine-Ring Soul Hook (Cửu Hoàn Câu Hồn)** | keystone | Hits apply `hooked`, +25% more damage vs `hooked` foes, +30% accuracy | -15% healing | Câu Triền |

## Rivalries & Synergies
- **Rival:** `No Escape from the Lash` vs `One-Finger Meridian Seal` (`chi_finger`).
- **Synergies:** Hard-counters high-evade builds like `phien` while amplifying `chi_finger` accuracy.

## World Trial (`ev_dao_trial_tien_whip`)
- **Hook:** `on_secret_realm` (`secret_realm`, `forest`, `ruin`) — *Dây leo linh xà quấn trụ đá trong bí cảnh* (Serpent Vines Coiling a Secret-Realm Pillar).
- **Choices:** Glimpse `tien_whip`, gain 1 tree point, scribe a `dao_slip`, or slip past the vines.
