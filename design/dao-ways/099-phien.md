# 099 · Phiến Đạo · *Thiết Cốt Thanh Phong* (Way of the Iron Fan)

- **Category:** `arms` · **Gating:** Open (`req: {}`)
- **Road:** Thanh Phong Lộ (`attack_pct` fan +2.0)
- **Theme stats:** `attack_pct`, `art_speed_pct`, `evade_pct`, `block_rating`, `pierce_pct`, `crit_chance_pct`, `artifact_attack_pct`, `resist_pct`

## Fantasy
Unfold an iron-ribbed fan to slice the air with wind-blade gusts, loose concealed needles from the ribs on every third strike or parry, and weave seamlessly between block and evade.

## Core Loop
1. Fire `fan` arts to build `Gale` (`phien_gale`, cap 5) via `Gathering Fan Tempest`, boosting damage and evade.
2. Alternate defensive triggers—`Iron-Ribbed Bulwark` on block and `Startled-Swan Fan Dance` on evade—to keep art speed, crit, and damage surging.
3. Fire concealed `pierce` + `bleed` needles every 3rd `fan` hit (`Fan-Shadow Concealed Needles`) or on every evade/block (`Thousand Concealed Needles`).

## Facet Breakdown

### 1. Phong Nhận (Wind-Blade Gust)
- **Small:** `attack_pct` fan +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Quạt Sinh Phong (Fan Raises Wind): fan ×2.5 · Lưỡi Gió Mỏng (Thin Wind-Edge): phong ×2.5 · Cuồng Phong Thoáng Qua (Sudden Gust): art speed +2.0, fan +1.5
- **Major — Breeze-Blade Gust (Thanh Phong Phất Diện):** Your `fan` arts deal +20% more damage and grant +10% art speed for 3 s on cast.
- **Minor — Wind-Lifted Wrist (Gió Nhẹ Nâng Tay):** +10% wind damage.
- **Minor — Fold the Fan, Gather Qi (Hợp Phiến Tụ Khí):** Firing a `fan` art restores 2% qi (once per 2 s).

### 2. Ám Châm (Concealed Needles)
- **Small:** `pierce_pct` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Châm Ẩn Trong Nan (Rib-Hidden Needles): pierce ×2.5 · Phóng Châm Điểm Yếu (Vital Needle): crit chance ×2.5 · Mũi Nhọn Xuyên Thấu (Needle Pierce): pierce +1.5, pierce attack +1.5
- **Major — Fan-Shadow Concealed Needles (Phiến Ảnh Ám Châm):** Every 3rd `fan` hit fires a concealed needle (50% power) that applies 1 `bleed` stack.
- **Minor — Needle-Sharp Tip (Đầu Châm Sắc Bén):** +12% pierce damage while above 50% health.
- **Minor — Concealed Needle Craft (Chế Tác Ám Khí):** +8% talisman ink efficiency in crafting.

### 3. Thiết Cốt (Iron-Ribbed Guard)
- **Small:** `block_rating` +2.0 · `artifact_attack_pct` fan +1.5
- **Stat notables:** Nan Sắt Đỡ Đao (Iron Ribs Parry Blades): block rating ×3.0 · Xương Quạt Cứng Cỏi (Tempered Fan Spine): fan artifact attack ×2.5 · Khép Mở Như Thuẫn (Open-Shut Shield): block rating +1.5, physical resist +1.5
- **Major — Iron-Ribbed Bulwark (Thiết Cốt Ngưng Phong):** Blocking a hit grants +12% evade for 3 s and empowers your next `fan` art with +18% more damage.
- **Minor — Soft Block (Đỡ Nhẹ Hóa Nặng):** +10 block rating.
- **Minor — Wind-Tamed Coat (Kháng Phong Hàn):** +10% all resistances when above 60% health.

### 4. Phiến Vũ (Fan-Dance Grace)
- **Small:** `evade_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Bước Nhảy Phiến Vũ (Fan-Dance Step): evade ×2.5 · Xoay Quạt Đổi Thế (Spinning Fan Turn): art speed ×2.5 · Lướt Gió (Wind-Skimming Grace): evade +1.5, crit chance +1.5
- **Major — Startled-Swan Fan Dance (Phiến Vũ Kinh Hồng):** Evading an attack grants +15% art speed and +15% crit chance for 3 s.
- **Minor — Sleeve-Breeze Grace (Áo Tay Phất Gió):** +8% evade after firing a `fan` art (for 2.5 s).
- **Minor — Poised Bearing (Phong Thái Tao Nhã):** +8% destiny luck in social encounters.

### 5. Tụ Phong (Gathering Gale)
- **Small:** `attack_pct` fan +1.5 · `evade_pct` +1.5
- **Stat notables:** Gom Gió Vào Nan (Gather Wind in the Ribs): fan ×2.5 · Lốc Xoáy Đầu Phiến (Tip Vortex): crit chance +2.0, pierce +1.5 · Khí Thanh Thản (Clear Gale): art speed +1.5, phong resist +2.0
- **Major — Gathering Fan Tempest (Tụ Phong Thành Bão):** Each `fan` art fired grants 1 Gale (cap 5): +5% more damage and +2% evade per stack.
- **Minor — Flick of the Wrist (Phất Tay Gây Gió):** Start each fight with 2 Gale stacks.
- **Minor — Dispel the Haze (Thổi Tan Khói Bụi):** At 5 Gale, your next `fan` art cleanses 1 debuff on you (once per 6 s).

## Capstones
| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Gale-Ribbed Iron Fan (Thiết Cốt Cuồng Phong)** | keystone | `fan` arts deal +30% more damage and gain +20% art speed | -20% all resistances | Phong Nhận |
| **Thousand Concealed Needles (Bạo Vũ Lê Hoa)** | keystone | On evade or block, launch a concealed needle (55% power, applies `bleed`) | -15% health regen | Ám Châm |
| **Grace of the Unfolding Fan (Khai Phiến Sinh Phong)** | keystone | +18% evade, +18 block rating, and each `fan` art grants +6% more damage (cap 5) | -20% life leech | Phiến Vũ |

## Rivalries & Synergies
- **Rival:** `Grace of the Unfolding Fan` vs `Mountain-Splitting Cleave` (`phu_axe`).
- **Tags:** `Gale-Ribbed Iron Fan` and `Grace of the Unfolding Fan` require `fan`.

## World Trial (`ev_dao_trial_phien`)
- **Hook:** `on_arrive` (`sect`, `market`, `ruin`) — *Cây quạt thiết cốt trên án thư cổ* (An Iron-Ribbed Fan on an Abandoned Desk).
- **Choices:** Glimpse `phien`, gain 1 tree point, scribe a `dao_slip`, or fold the fan neatly and depart.
