# 168 · Thuần Phác Đạo · *Đại Phác Bất Điêu* (Way of Uncarved Simplicity)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_thuan_phac`
> **Road:** Phác Ngọc Lộ (`attack_pct` +2.0)
> **Theme stats:** `attack_pct`, `basic_speed_pct`, `khi_huyet_pct`, `defense_pct`, `resist_pct`, `accuracy_pct`, `dao_tam`, `body_shield_pct`

## Build directions

1. **Uncarved Basic Mastery.** Stack raw basic attack power, attack, and basic speed to overwhelm foes with direct, unadorned strikes.
2. **Void of Ornament.** Forego elemental buff stacking altogether to unlock +20%/+30% bonus damage and damage reduction.
3. **Plain Fist Anti-Artifice.** Strip enemy buffs on hit and cleanse debuffs when struck by flashy arts, punishing buff-reliant opponents.

## Facets

### 1. Mộc Phác (Uncarved Wood)
- **Small:** `attack_pct` +1.5 · `basic_speed_pct` +1.0
- **Stat notables:** Nguyên Mộc (Raw Timber): `attack_pct` +2.5 · Trực Quyền (Direct Blow): `basic_speed_pct` +2.5 · Lực Thuần (Pure Force): `attack_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Great Skill Seems Clumsy (Đại Xảo Nhược Chuyết).** Gain +20% basic attack power and +10% attack.
  - Minor: Straight Strike (Đòn Thẳng). +12% basic attack power.
  - Minor: Steady Grip (Tay Vững). +8% accuracy.

### 2. Vô Hoa (Stripped of Ornament)
- **Small:** `attack_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Tố Diện (Plain Face): `attack_pct` +2.5 · Khử Hoa (Shed Ornament): `dao_tam` +2.5 · Chân Lực (Unadorned Might): `attack_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Shed Ornament for Substance (Tẩy Hoa Quy Phác).** Deal +20% more damage while you have no active elemental buffs.
  - Minor: No Borrowed Colors (Không Mượn Sắc). +10% damage dealt on basic hits.
  - Minor: True Frame (Bản Thể). +8% attack.

### 3. Thuần Nhất (Single-Minded)
- **Small:** `accuracy_pct` +1.5 · `basic_speed_pct` +1.0
- **Stat notables:** Chuyên Tâm (Single Focus): `accuracy_pct` +2.5 · Liên Đả (Plain Cadence): `basic_speed_pct` +2.0, `attack_pct` +1.0 · Bất Tạp (Unmixed Intent): `dao_tam` +2.0, `accuracy_pct` +1.0
- **Effects:**
  - **Major: One Blade Straight In (Đơn Đao Trực Nhập).** Your basic hits gain +15% pierce and +12% critical chance.
  - Minor: One Mastered Move (Một Chiêu Thuần Thục). +8% pierce.
  - Minor: Tight Form (Chặt Chẽ). +8% basic speed.

### 4. Tinh Chất (Pure Substance)
- **Small:** `khi_huyet_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Cân Cốt (Sinew and Bone): `khi_huyet_pct` +2.5 · Thân Dày (Solid Frame): `defense_pct` +2.5 · Thiết Bì (Weathered Hide): `body_shield_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Unbroken Substance (Chân Chất Bất Phá).** Gain +15% defense and +15% status resist.
  - Minor: Honest Forging (Chất Phác Luyện Khí). Refining gear yields +8% success rate through steady hammering.
  - Minor: Sturdy Body (Thân Cứng). +10% defense.

### 5. Quy Chân (Return to Truth)
- **Small:** `resist_pct` +1.5 · `body_shield_pct` +1.0
- **Stat notables:** Phản Chân (Return to True): `resist_pct` +2.5 · Hộ Chân (Guard the Core): `body_shield_pct` +2.0, `khi_huyet_pct` +1.0 · Bất Hoặc (Undazzled): `dao_tam` +2.0, `resist_pct` +1.0
- **Effects:**
  - **Major: Return to the Uncarved (Phản Phác Quy Chân).** When struck by a foe art, cleanse 1 debuff and heal 2.5% max HP (once per 4 s).
  - Minor: See Through Show (Phá Huyễn). +10% resist.
  - Minor: Plain Composure (Tự Tại). +8% soul resist.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Uncarved Block Supremacy (Đại Phác Bất Điêu)** | keystone | Gain +45% basic attack power and +15% basic speed | Your art speed is reduced by 40% | Mộc Phác |
| **Void of Ornament (Vô Hoa Tịch Diệt)** | keystone | Deal +30% more damage and take 12% less damage while you have no active elemental buffs | Your elemental buff duration is reduced by 50% | Vô Hoa |
| **Plain Fist Breaks Artifice (Phác Quyền Phá Xảo)** | keystone | Your basic hits strip 1 buff from the foe (once per 2.5 s) and deal +15% more damage against buffed foes | Your art cost reduction is lowered by 15% | Quy Chân |

## Rivalries & Synergies

- **Rival:** `thuan_phac` (*Uncarved Block Supremacy*) vs `do_the` (*Lotus of Pure Deliverance*) — raw unadorned martial force versus radiant purifying artifice.
- **Synergies:** Pairs naturally with `can_cu` for basic-attack scaling or `tich_tinh` for anti-art composure.

## World Trial

- **`ev_dao_trial_thuan_phac`** (`on_discover` at `mountain`, `forest`, `ruin`): An ancient uncarved timber log radiating heavy, unadorned presence. Offers Glimpse (`thuan_phac`), Resonance (+1 tree point), Dao Slip (`thuan_phac`), or a quiet departure.
