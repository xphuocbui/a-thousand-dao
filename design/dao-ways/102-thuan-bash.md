# 102 · Thuẫn Kích Đạo · *Bất Động Thiết Thuẫn* (Way of the Shield Bash)

- **Category:** `arms` · **Gating:** Open (`req: {}`)
- **Road:** Thiết Thuẫn Lộ (`block_rating` +3.0)
- **Theme stats:** `block_rating`, `body_shield_pct`, `defense_pct`, `resist_pct`, `attack_pct`, `artifact_defense_pct`, `khi_huyet_pct`, `ward_efficiency_pct`

## Fantasy
Turn an iron bastion into a battering ram—stacking `block_rating` and `body_shield_pct` so every blocked blow triggers a blunt counter-ram, return damage, and crushing `weighed` slams.

## Core Loop
1. Open with a 10% max-health shield (`Raise the Shield`) and maintain shield uptime via `Body-Shield Rampart`.
2. Every `blocked` hit triggers `Shield Counter-Ram` (free blunt hit + return damage), applies `off_guard` (`Staggering Ram`), heals (`Tireless Guard`), and builds `Bastion` stacks (`Shield-Backed Blow`).
3. Lock down the frontline with `Immovable Iron Citadel` (`unmoved`, `double_block`, 25% damage dampening) or `Iron Bastion Counter-Ram`.

## Facet Breakdown

### 1. Thiết Bích (Iron Wall)
- **Small:** `block_rating` +2.5 · `defense_pct` +2.0
- **Stat notables:** Mặt Thuẫn Dày (Thick Shield Face): block rating ×3.5 · Khí Giáp Kiên Cố (Solid Defense): defense ×3.0 · Lấy Thủ Làm Công (Defense as Offense): block rating +2.5, physical +2.0
- **Major — Iron-Wall Bastion (Thiết Bích Đồng Tường):** Gain +20 block rating and +12% damage dampening while you have a shield active.
- **Minor — Raise the Shield (Dựng Thuẫn Khai Trận):** At fight start, gain a shield equal to 10% of your max health.
- **Minor — Hold the Rim (Giữ Mặt Thuẫn):** +10% all resistances while you have a shield.

### 2. Phản Xung (Counter-Ram)
- **Small:** `block_rating` +2.0 · `attack_pct` physical +1.5
- **Stat notables:** Đỡ Rồi Húc (Block & Ram): block rating ×2.5 · Mặt Thuẫn Nện Mạnh (Heavy Rim Slam): physical ×2.5 · Phản Chấn Sắc Bén (Sharp Rebound): block rating +1.5, weapon +1.5
- **Major — Shield Counter-Ram (Thuẫn Kích Phản Xung):** Whenever you block a hit, strike back with a blunt shield-ram (60% power, once per 0.8 s) and return 15% damage.
- **Minor — Staggering Ram (Húc Choáng Váng):** Blocking a hit applies `off_guard` to the attacker for 2.5 s (once per 2 s).
- **Minor — Counter Momentum (Đà Phản Kích):** After blocking, gain +12% more damage for 3 s.

### 3. Hộ Thân (Body-Shield Bulwark)
- **Small:** `body_shield_pct` +2.0 · `artifact_defense_pct` +2.0
- **Stat notables:** Hộ Thể Kiên Cố (Dense Body-Shield): body shield ×3.0 · Thuẫn Khí Hộ Tâm (Shield-Core Guard): artifact defense ×3.0 · Che Chở Toàn Thân (Full-Body Cover): body shield +2.0, health +1.5
- **Major — Body-Shield Rampart (Hộ Thân Thiết Giáp):** When you are hit, gain a shield equal to 3% of max health (once per 2 s) and +10% ward power.
- **Minor — Enduring Body-Shield (Khí Thuẫn Bền Bỉ):** +15% shield hold and +10% ward power.
- **Minor — Guard the Line (Bảo Vệ Đồng Hành):** +8% companion power when traveling with allies.

### 4. Trấn Áp (Crushing Bash)
- **Small:** `attack_pct` physical +1.5 · `khi_huyet_pct` +1.0
- **Stat notables:** Lấy Thịt Đè Người (Crushing Advance): health ×1.5 · Húc Vỡ Thế Công (Break the Charge): physical ×2.5 · Uy Lực Trọng Thuẫn (Heavy Shield Force): weapon +1.5, block rating +2.0
- **Major — Crushing Shield Advance (Trọng Thuẫn Trấn Áp):** Your physical hits deal +22% more damage while you have a shield, and apply `weighed` for 3 s (once per 3 s).
- **Minor — Crush Resistance (Đè Bẹp Sức Kháng):** +12% physical penetration while you have a shield.
- **Minor — Shield-Backed Blow (Thuẫn Đỡ Phản Đòn):** Each blocked hit grants 1 Bastion stack (cap 5): +4% more damage per stack.

### 5. Bất Động (Immovable Bastion)
- **Small:** `resist_pct` physical +2.0 · `ward_efficiency_pct` +1.5
- **Stat notables:** Vững Như Thái Sơn (Mount Tai Stance): physical resist ×2.5 · Trận Thuẫn Bất Phá (Unbroken Bulwark): ward efficiency ×2.5 · Tâm Tĩnh Như Băng (Calm Behind Iron): defense +2.0, block rating +1.5
- **Major — Immovable Fortress (Bất Động Như Sơn):** You stand unmoved with +15% all resistances and +20 block rating while above 40% health.
- **Minor — Tireless Guard (Chống Đỡ Bền Bỉ):** Blocking a hit restores 1.5% health (once per 1.5 s).
- **Minor — Calm Guard, Rest Qi (Tĩnh Thủ Dưỡng Khí):** +10% qi regen while you have a shield.

## Capstones
| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Iron Bastion Counter-Ram (Thiết Thuẫn Phản Xung)** | keystone | Every blocked hit triggers a blunt shield-ram (75% power) and returns 25% damage | -25% evade | Phản Xung |
| **Juggernaut Shield Slam (Trọng Thuẫn Chấn Kích)** | keystone | +30 block rating and +28% more damage while you have a shield | -20% art speed | Trấn Áp |
| **Immovable Iron Citadel (Bất Động Thành Lũy)** | keystone | Stand unmoved, double block effectiveness, take 25% less damage while shielded | You cannot evade | Bất Động |

## Rivalries & Synergies
- **Rival:** `Immovable Iron Citadel` vs `Apex Predator's Rend` (`trao`).
- **Tags:** `Immovable Iron Citadel` requires `body_shield`.

## World Trial (`ev_dao_trial_thuan_bash`)
- **Hook:** `on_tribulation_end` (`mountain`, `ruin`, `sect`) — *Tấm thiết thuẫn bất động giữa dấu tích thiên kiếp* (An Unbroken Iron Shield Amidst Tribulation Ash).
- **Choices:** Glimpse `thuan_bash`, gain 1 tree point, scribe a `dao_slip`, or steady your breath and depart.
