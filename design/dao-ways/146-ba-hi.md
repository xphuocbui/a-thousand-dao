# 146 · Bá Hí Đạo · *Bách Diện Hí Trường* (Way of the Painted Mask)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_ba_hi`
> **Road:** Bá Hí Lộ (`evade_pct` +2.0)
> **Theme stats:** `evade_pct`, `crit_chance_pct`, `art_speed_pct`, `accuracy_pct`, `stealth`, `escape_pct`, `crit_damage_pct`, `attack_pct`

## Build directions

1. **Two-Mask Stance Rhythm.** Toggle between Crimson Mask (critical burst) and Pale Mask (evasion and art speed) with every art cast.
2. **Paper Decoy Misdirection.** Summon decoys below health thresholds and chain decoy hits into Veiled windows for guaranteed critical follow-ups.
3. **Stage Mimicry Counter.** React whenever the foe fires an art with +18% art speed and a free counter micro-hit.

## Facets

### 1. Biến Diện (Changing Faces)
- **Small:** `evade_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Hoán Diện (Swap the Mask): `art_speed_pct` +2.5 · Ẩn Hình (Slip the Gaze): `evade_pct` +2.5 · Linh Hoạt (Stage Agility): `evade_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Two-Mask Shift (Nhị Diện Luân Chuyển).** Each art toggles your mask stance: Crimson Mask grants +12% critical chance; Pale Mask grants +12% evade.
  - Minor: Mask Flick (Xoay Mặt Nạ). +8% art speed.
  - Minor: Stage Step (Bước Hí). +5% evade.

### 2. Thế Thân (Paper Decoy)
- **Small:** `evade_pct` +1.5 · `escape_pct` +1.5
- **Stat notables:** Hình Nhân Giấy (Paper Figure): `evade_pct` +2.5 · Thoát Xác (Shed the Shell): `escape_pct` +2.5 · Hư Ảnh (False Silhouette): `stealth` +2.0, `evade_pct` +1.5
- **Effects:**
  - **Major: Paper Decoy Substitute (Giấy Nhân Thế Mạng).** When you are hit below 65% health, summon a Decoy to absorb the next strike (once per 12 s).
  - Minor: Stage Veil (Màn Sương Sân Khấu). When your decoy is struck, gain Veiled for 2 s.
  - Minor: Slip Into Wings (Lẩn Bóng). +10% escape chance.

### 3. Nhại Ảnh (Mimicry Rhythm)
- **Small:** `accuracy_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Bắt Nhịp (Catch the Beat): `art_speed_pct` +2.5 · Ánh Gương (Stage Mirror): `accuracy_pct` +2.5 · Đáp Lời (Cue Response): `attack_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Mimic's Cue (Học Lỏm Chiêu Thức).** When the foe fires an art, gain +14% art speed and +10% accuracy for 3 s (once per 3 s).
  - Minor: Read the Cue (Đoán Chiêu). +10% accuracy.
  - Minor: Echoing Line (Nhại Tiếng). When you evade an attack, gain +10% critical chance for 3 s.

### 4. Huyết Trang (Crimson Greasepaint)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Son Đỏ (Vermilion Paint): `crit_chance_pct` +2.5 · Ác Diện (Fierce Visage): `crit_damage_pct` +2.5 · Kịch Đỉnh (Climax Strike): `attack_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Crimson Stage Climax (Huyết Trang Đoạt Mục).** While Veiled or right after evading, your next hit gains +22% critical chance and +20% critical damage.
  - Minor: Sharp Brushline (Nét Vẽ Sắc). +6% critical chance.
  - Minor: Startling Visage (Sắc Mặt Kinh Hồn). Your critical strikes apply 1 Off-Guard stack for 1 s (once per 4 s).

### 5. Vũ Đài (Grand Stage)
- **Small:** `stealth` +1.5 · `attack_pct` +1.5
- **Stat notables:** Ẩn Tung (Stage Concealment): `stealth` +2.5 · Khí Thế Hí (Theatrical Presence): `attack_pct` +2.5 · Chuyển Cảnh (Scene Shift): `escape_pct` +2.0, `stealth` +1.5
- **Effects:**
  - **Major: Curtain-Drop Feint (Hạ Màn Bất Ngờ).** At fight start, gain Veiled for 3 s and +15% art speed for 4 s.
  - Minor: Stagecraft (Khéo Ăn Nói). During sect and social missions, theatrical charm grants +10% mission income.
  - Minor: Backstage Exit (Lối Thoát Kín). +8% escape chance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Hundred-Faced Stage Mask (Bách Biến Hí Diện)** | keystone | Every time you fire an art, toggle mask stance: Red Mask grants +20% critical chance and +15% damage; White Mask grants +16% evade and +15% art speed | Max health is reduced by 12% | Biến Diện |
| **Golden Cicada Sheds Its Shell (Kim Thiền Thoát Xác)** | keystone | When you drop below 50% health, summon a Decoy and gain Veiled for 3 s (once per fight) | Block rating is reduced by 25% | Thế Thân |
| **Mirror the Foe's Stage (Dĩ Bỉ Chi Đạo)** | keystone | When the foe fires an art, gain +18% art speed for 3 s and loose a free counter micro-hit (`c_trig` 0.35, once per 3 s) | Healing received is reduced by 20% | Nhại Ảnh |

## Rivalries & Synergies

- **Rival:** `huong` (*Censer Anchors the Soul*), `dieu_carve` (*One Chisel, One Form*), and `su_chron` (*Iron Brush of the Annals*) vs `ba_hi` (*Hundred-Faced Stage Mask*) — evasive mask deception vs unmoving stone, iron annals, and anchored soul.
- **Synergies:** Pairs naturally with evade-crit, stealth, and fast art-cycling builds.

## World Trial

- **`ev_dao_trial_ba_hi`** (`on_discover` at `city`, `market`, `ruin`): A wooden chest backstage in an abandoned playhouse holding crimson and pale masks beside folded paper decoys. Offers Glimpse (`ba_hi`), Resonance (+1 tree point), Dao Slip (`ba_hi`), or a quiet departure.
