# 224 · Thiên La Đạo · *Thiên La Địa Võng* (Way of the Sky Net)

> **Category:** `defense` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_thien_luoi`
> **Road:** Thiên Tơ Lộ (`body_shield_pct` +2.5)
> **Theme stats:** `body_shield_pct`, `ward_efficiency_pct`, `cast_ward_duration_pct`, `status_resist_pct`, `evade_pct`, `resist_pct`, `timer_resist_pct`, `defense_pct`

## Build directions

1. **Snare-on-Ward.** Refresh silk ward shields so every absorbed strike stacks Snared and Slowed Time onto the attacker.
2. **Ten-Thousand-Knot Suppression.** Lock foes at 3+ Snared stacks to cut their outgoing damage by 18% and drain their tempo.
3. **Silk-Shroud Evasion.** Combine extended cast ward duration with evade bonuses while shielded.

## Facets

### 1. Thiên Tơ (Sky Silk)
- **Small:** `ward_efficiency_pct` +1.5 · `cast_ward_duration_pct` +1.5
- **Stat notables:** Tơ Trời (Celestial Thread): `ward_efficiency_pct` +2.5 · Bện Kín (Tight Weave): `cast_ward_duration_pct` +2.5 · Mạng Mỏng (Gossamer Mesh): `ward_efficiency_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Silk-Ward Entangle (Thiên Tơ Triền Địch).** Whenever your ward absorbs damage, inflict 1 Snared stack on the attacker for 4 s (once per 1 s).
  - Minor: Tenacious Strand (Sợi Bền). +12% cast ward duration.
  - Minor: Web Weaving (Đan Lưới). +10% ward efficiency.

### 2. Khóa Mạch (Snare Mesh)
- **Small:** `status_resist_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Thắt Nút (Draw the Knot): `status_resist_pct` +2.5 · Lưới Trói (Binding Mesh): `defense_pct` +2.5 · Khóa Nhịp (Pulse Snare): `defense_pct` +1.5, `timer_resist_pct` +1.5
- **Effects:**
  - **Major: Seven-Pace Snare Mesh (Võng Khóa Thất Bộ).** When hit, inflict 1 Slowed Time stack for 3 s (once per 2 s) and gain +8% damage dampening against Snared foes.
  - Minor: Cross-Thread (Dây Chằng). +12% status duration.
  - Minor: Taut Net (Căng Lưới). +8% damage dampening.

### 3. Lưới Tráo (Interlocking Ward)
- **Small:** `body_shield_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Lưới Kép (Double Mesh): `body_shield_pct` +2.5 · Áo Lụa Tráo (Silk Shroud): `resist_pct` +2.5 · Mắt Lưới (Mesh Node): `body_shield_pct` +1.5, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Interlocking Sky-Net (Liên Hoàn Thiên Võng).** On fight start and every 9 s, weave a 6% max-health ward shield for 5 s.
  - Minor: Fine Shroud (Tráo Mỏng). +8% all resistances.
  - Minor: Gather Silk (Gom Tơ). When your shield is broken, gain +12% evade for 3 s.

### 4. Thu Văn (Silk Knot)
- **Small:** `evade_pct` +1.5 · `ward_efficiency_pct` +1.5
- **Stat notables:** Lách Lưới (Slip the Web): `evade_pct` +2.5 · Vân Tơ (Cloud Silk): `ward_efficiency_pct` +2.5 · Ánh Lụa (Silk Gleam): `evade_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Silk-Knot Evasion (Thu Văn Tịch Ảnh).** While shielded, gain +10% evade; when you evade, gain +15% ward efficiency for 4 s.
  - Minor: Light Step (Nhẹ Bước). +6% evade.
  - Minor: Silk Harvest (Thu Hoạch Tơ). +10% mission income from wild silk and spirit-beast bounties.

### 5. Bất Thoát (Inescapable Web)
- **Small:** `timer_resist_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Kháng Thời (Time-Anchor Silk): `timer_resist_pct` +2.5 · Bền Lưới (Unbroken Strand): `resist_pct` +2.5 · Giữ Thế (Hold the Thread): `timer_resist_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Inescapable Sky-Net (Thiên La Bất Thoát).** When a foe strikes you while Snared, restore 2% max linh lực and gain 1 Wind buff stack (once per 2 s).
  - Minor: Thread Anchor (Neo Thời Gian). +12% timer resistance.
  - Minor: Hold the Strands (Giữ Khí). +10% cleanse resistance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Heavenly Silk Snare-Ward (Thiên La Tơ Trói Hồn)** | keystone | Whenever your ward absorbs damage, inflict 2 Snared stacks (4 s) and gain 1 Sky Silk stack (cap 5, +4% ward efficiency each) | Reduces direct attack by 10% | Thiên Tơ |
| **Ten-Thousand-Knot Binding (Vạn Kết Thiên Võng)** | keystone | Foes with 3 or more Snared stacks deal 18% less damage to you and suffer -15% art speed | Cast wards cost +10% more linh lực | Khóa Mạch |
| **Unbreakable Sky-Net Dome (Thiên La Bất Phá Tráo)** | keystone | Your cast wards last +35% longer and grant +15% evade while active | Reduces block rating by 12 | Lưới Tráo |

## Rivalries & Synergies

- **Rival:** `thien_luoi` (*Heavenly Silk Snare-Ward*) vs `phien_thuyen` (*Gale-Winged Spirit Sail*) — ensnaring sky-net vs swift wind-sail transit.
- **Synergies:** Excels with cast-ward arts and status-duration builds.

## World Trial

- **`ev_dao_trial_thien_luoi`** (`on_arrive` at `forest`, `ruin`, `mountain`): A spirit-silk web stretched across a misty gorge. Offers Glimpse (`thien_luoi`), Resonance (+1 tree point), Dao Slip (`thien_luoi`), or a quiet departure.
