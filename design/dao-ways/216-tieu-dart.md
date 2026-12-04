# 216 · Tiêu Đạo · *Phi Tiêu Đoạt Mệnh* (Way of Throwing Darts)

> **Category:** `arms` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_tieu_dart`
> **Road:** Linh Tiêu Lộ (`basic_speed_pct` +2.0)
> **Theme stats:** `basic_speed_pct`, `evade_pct`, `accuracy_pct`, `crit_chance_pct`, `pierce_pct`, `status_duration_pct`, `escape_pct`, `attack_pct`

## Build directions

1. **Opening Ambush Salvo.** Front-load *Opening Three-Dart Salvo* and *First Dart Decides the Duel* to overwhelm foes in the opening 5 seconds of combat.
2. **Barbed Bleed Kiting.** Stack Bleed with *Barbed Blood-Dart* and extend pulses with *Reverse Barb* while *Hundred-Barb Heart-Render* slices through wards.
3. **Evasive Counter-Volley.** Pair high evade with *Kiting Backstep Dart* and *Shadow-Step Dart Ghost* to turn every dodged blow into a free dart counter and qi recovery.

## Facets

### 1. Tiên Phát (Opening Salvo)
- **Small:** `basic_speed_pct` +1.5 · `accuracy_pct` +1.0
- **Stat notables:** Xuất Thủ Nhanh (Quick Draw): `basic_speed_pct` +2.5 · Bách Bộ (Hundred-Pace Aim): `accuracy_pct` +2.5 · Ám Tập (Ambush Volley): `basic_speed_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Opening Three-Dart Salvo (Khai Cuộc Tam Tiêu).** At the start of combat, gain +35% opening haste for 4 s and loose an immediate free dart hit (`c_trig` 0.45).
  - Minor: Sleeve-Hidden Darts (Giấu Tiêu Trong Áo). +10% basic speed.
  - Minor: Locked Sight (Định Mục Tiêu). +10% accuracy.

### 2. Đảo Ngạnh (Barbed Bleed)
- **Small:** `pierce_pct` +1.5 · `status_duration_pct` +1.0
- **Stat notables:** Ngạnh Sắc (Jagged Barb): `pierce_pct` +2.5 · Rỉ Máu (Lingering Wound): `status_duration_pct` +2.5 · Xuyên Da (Flesh-Biting Tip): `attack_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Barbed Blood-Dart (Đảo Ngạnh Huyết Tiêu).** Your hits apply 1 Bleed stack for 5 s (once per 0.8 s); hitting a bleeding foe grants +12% pierce.
  - Minor: Reverse Barb (Móc Ngược). Your crits extend foe Bleed by 1 pulse (once per 1.5 s).
  - Minor: Honed Barb (Mài Đầu Ngạnh). +8% pierce.

### 3. Du Kích (Kiting Stride)
- **Small:** `evade_pct` +1.5 · `escape_pct` +1.0
- **Stat notables:** Thoái Bộ (Backstep Throw): `evade_pct` +2.5 · Thoát Thân (Slip Away): `escape_pct` +2.5 · Thân Pháp Nhẹ (Feather Step): `evade_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Kiting Backstep Dart (Thoái Bộ Hồi Tiêu).** Whenever you evade an attack, fire a free dart hit (`c_trig` 0.40, once per 1 s) and gain +8% evade for 3 s.
  - Minor: Swift Retreat (Bước Lùi Nhanh). +6% evade.
  - Minor: Forest Trailcraft (Đường Rừng Quen Thuộc). +12% escape chance.

### 4. Liên Tiêu (Chain Volley)
- **Small:** `crit_chance_pct` +1.5 · `basic_speed_pct` +1.0
- **Stat notables:** Song Tiêu (Twin Throw): `basic_speed_pct` +2.5 · Điểm Chí Mạng (Vital Mark): `crit_chance_pct` +2.0 · Liên Hoàn (Unbroken Volley): `crit_chance_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: String-of-Pearls Dart Volley (Liên Châu Phi Tiêu).** Every 5 hits you land launch an extra free dart hit (`c_trig` 0.40) that is guaranteed to crit if the foe is bleeding.
  - Minor: Supple Wrist (Cổ Tay Dẻo). +6% critical chance.
  - Minor: Gap-Seeking Eye (Nhắm Khe Hở). +8% attack.

### 5. Linh Vũ (Wind-Guided Flight)
- **Small:** `accuracy_pct` +1.5 · `evade_pct` +1.0
- **Stat notables:** Theo Gió (Ride the Gust): `evade_pct` +2.5 · Chuẩn Xác (Wind-True Aim): `accuracy_pct` +2.5 · Lướt Bóng (Skimming Flight): `basic_speed_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Wind-Borne Dart Scatter (Ngự Phong Tán Tiêu).** Your hits gain +15% accuracy and apply 1 Snared stack for 3 s (once per 2 s).
  - Minor: Balanced Fletching (Cân Bằng Tiêu). +10% status duration.
  - Minor: Small-Game Precision (Săn Thú Nhỏ). +10% hunting yield during travels.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **First Dart Decides the Duel (Nhất Tiêu Định Cục)** | keystone | During the first 5 s of combat, your hits deal +28% more damage and have +20% critical chance | After 12 s of combat, your basic speed is reduced by 10% | Tiên Phát |
| **Hundred-Barb Heart-Render (Bách Ngạnh Toản Tâm)** | keystone | Against foes with 3 or more Bleed stacks, your hits ignore 25% of their ward and deal +22% more damage | Your max health is reduced by 12% | Đảo Ngạnh |
| **Shadow-Step Dart Ghost (Ảnh Bộ Vô Tung)** | keystone | Evading an attack restores 2% max qi and grants +15% critical chance on your next hit (once per 1 s) | Cannot gain block rating above 10% | Du Kích |

## Rivalries & Synergies

- **Rival:** `tieu_dart` (*First Dart Decides the Duel*) vs `truong_staff` (*Scepter Anchoring Mountains*) — explosive opening ambush vs immovable endurance.
- **Synergies:** Excels with Bleed-stacking and evade-counter builds.

## World Trial

- **`ev_dao_trial_tieu_dart`** (`on_arrive` at `forest`, `ruin`, `market`): Three barbed throwing darts pinned in a triangle into an old pine trunk above a weathered leather satchel. Offers Glimpse (`tieu_dart`), Resonance (+1 tree point), Dao Slip (`tieu_dart`), or leaving the relics undisturbed.
