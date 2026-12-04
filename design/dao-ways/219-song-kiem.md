# 219 · Song Nhận Đạo · *Tả Hữu Song Nhận* (Way of Twin Blades)

> **Category:** `arms` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_song_kiem`
> **Road:** Song Nhận Lộ (`basic_speed_pct` +2.0)
> **Theme stats:** `basic_speed_pct`, `crit_chance_pct`, `crit_damage_pct`, `pierce_pct`, `attack_pct`, `evade_pct`, `accuracy_pct`, `linh_luc_on_crit_pct`

## Build directions

1. **Odd/Even Polarity.** Odd hits (*Left Blade Sundering*) apply Sundered and armor penetration; even hits (*Right Blade Lethal Crit*) surge with +25% crit chance and +30% crit damage.
2. **Alternating Flow.** Stack *Twin-Blade Polarity Flow* up to 4 times for +24% basic speed, unlocking *One Heart, Two Blades* accuracy and crit bonuses.
3. **Scissor Convergence.** Trigger bonus Left Blade cuts whenever the Right Blade crits via *Paired-Edge Convergence*.

## Facets

### 1. Tả Nhận (Left Sunder Blade)
- **Small:** `pierce_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Tả Phá (Left Cleave): `pierce_pct` +2.5 · Mở Thế (Open the Guard): `attack_pct` +2.5 · Chém Ngang (Cross Cut): `pierce_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Left Blade Sundering (Tả Nhận Phá Giáp).** Odd-numbered hits (Left Blade) apply 1 Sundered stack for 4 s and gain +15% armor penetration.
  - Minor: Heavy Left Edge (Lưỡi Trái Nặng). +8% pierce.
  - Minor: Armor-Seeking Cut (Đánh Vào Giáp). +8% attack.

### 2. Hữu Nhận (Right Crit Blade)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Hữu Sát (Right Edge Kill): `crit_chance_pct` +2.0 · Đoạt Mệnh (Lethal Follow): `crit_damage_pct` +3.0 · Chém Chéo (Cross-Slash): `crit_chance_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Right Blade Lethal Crit (Hữu Nhận Tất Sát).** Even-numbered hits (Right Blade) gain +25% critical chance and +30% critical damage.
  - Minor: Keen Right Edge (Lưỡi Phải Bén). +6% critical chance.
  - Minor: Deepen the Cut (Nhân Đôi Vết Chém). +12% critical damage.

### 3. Song Lưu (Alternating Flow)
- **Small:** `basic_speed_pct` +1.5 · `accuracy_pct` +1.0
- **Stat notables:** Luân Phiên (Swift Alternation): `basic_speed_pct` +2.5 · Không Kẽ Hở (Seamless Tempo): `accuracy_pct` +2.5 · Song Ảnh (Twin Blur): `basic_speed_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Twin-Blade Polarity Flow (Âm Dương Song Chuyển).** Every time you alternate from Left to Right Blade, gain +6% basic speed for 4 s (stacks up to 4 times).
  - Minor: Quick Hand-Swap (Đổi Tay Nhanh). +8% basic speed.
  - Minor: Twin-Edge Sight (Mắt Theo Song Đao). +10% accuracy.

### 4. Song Thủ (Cross-Parry)
- **Small:** `evade_pct` +1.5 · `linh_luc_on_crit_pct` +1.0
- **Stat notables:** Gạt Đôi (Twin Deflect): `evade_pct` +2.5 · Hấp Khí (Blade Breath): `linh_luc_on_crit_pct` +2.5 · Lách Thân (Weaving Step): `evade_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Crossed-Blade Riposte (Song Nhận Giao Phong).** When you evade an attack, strike back with a twin-blade riposte (`c_trig` 0.42, once per 1.2 s).
  - Minor: Cross-Step (Bước Chéo). +5% evade.
  - Minor: Qi on the Edge (Tụ Linh Qua Lưỡi). Your crits restore 1.5% max qi (once per 1 s).

### 5. Giao Nhận (Scissor Convergence)
- **Small:** `attack_pct` +1.5 · `crit_chance_pct` +1.0
- **Stat notables:** Khép Kéo (Scissor Snap): `attack_pct` +2.5 · Đoạt Thế (Seize Tempo): `crit_chance_pct` +2.0 · Song Khí Hợp Nhất (Twin Qi Union): `attack_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Paired-Edge Convergence (Song Nhận Hợp Bích).** When you crit on an even Right Blade hit, trigger a bonus Left Blade cut (`c_trig` 0.35, once per 1.5 s).
  - Minor: Twin Advance (Song Đao Tề Tiến). +8% attack.
  - Minor: Ambidextrous Drill (Luyện Song Thủ). Gain +8% technique mastery speed.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Left Sunders, Right Slays (Tả Phá Hữu Sát)** | keystone | Right Blade hits against Sundered foes deal +30% more damage and bypass 20% ward | You cannot equip or trigger ward shields above 10% max health | Tả Nhận |
| **Twin-Blade Tempest (Song Nhận Loạn Vũ)** | keystone | Every 6th hit fires an art-speed twin slash (`c_trig` 0.50) that applies Bleed for 4 s | Your defense is reduced by 15% | Hữu Nhận |
| **One Heart, Two Blades (Tâm Ý Tương Thông)** | keystone | At 4 stacks of Twin-Blade Polarity Flow, your basic hits gain +15% critical chance and ignore 25% of foe evade | Your art cost is increased by 15% | Song Lưu |

## Rivalries & Synergies

- **Rivals:** `song_kiem` (*Left Sunders, Right Slays*) vs `chuong_bell` (*Unbreakable Golden Bell*) and `no_crossbow` (*Ten-Bolt Repeating Arbalest*).
- **Synergies:** Thrives on basic-attack speed, crit-damage multipliers, and qi-on-crit sustain.

## World Trial

- **`ev_dao_trial_song_kiem`** (`on_fight_end` at `ruin`, `mountain`, `forest`): A pair of short blades crossed in a blue flagstone — one thick-spined for sundering, one slender for lethal strikes. Offers Glimpse (`song_kiem`), Resonance (+1 tree point), Dao Slip (`song_kiem`), or leaving them crossed.
