# 299 · Bất Định Đạo · *Vô Thường Biến Ảo* (Way of Infinite Uncertainty)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_bat_dinh`
> **Road:** Bất Định Lộ (`crit_chance_pct` +2.0)
> **Theme stats:** `crit_chance_pct`, `evade_pct`, `basic_speed_pct`, `art_speed_pct`, `crit_damage_pct`, `co_duyen_pct`, `escape_pct`, `accuracy_pct`

## Build directions

1. **Shifting Pulse.** Every 3 s, cycle your Uncertainty phase (cap 3): gain +8% evade and +10% basic speed, shifting rhythm each pulse.
2. **Capricious Strike.** Your hits have a 25% chance to deal +30% crit damage and grant +6% crit chance for 3 s (once per 1.5 s).
3. **Disrupting Order.** When you evade or crit, inflict Off Guard on the foe for 1 s and Blinded for 2 s (once per 2 s).

## Facets

### 1. Biến Nhuận (Shifting Pulse)
- **Small:** `evade_pct` +2.0 · `basic_speed_pct` +1.5
- **Stat notables:** Bước Vô Định (Erratic Step): `evade_pct` +2.5 · Nhịp Nhảy Cói (Skipping Pulse): `basic_speed_pct` +2.5 · Khó Đoán (Unpredictable): `evade_pct` +2.0, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Xúc Xắc Vô Thường (Dice of Impermanence).** Every 3 s, cycle your Uncertainty phase (cap 3): gain +8% evade and +10% basic speed, shifting rhythm each pulse.
  - Minor: Chuyển Thân (Erratic Slip). +6% evade.
  - Minor: Đổi Nhịp (Shift Cadence). +8% basic speed.

### 2. Ngẫu Nhiên Kích (Capricious Strike)
- **Small:** `crit_chance_pct` +2.0 · `crit_damage_pct` +1.5
- **Stat notables:** Đòn Bất Ngờ (Sudden Flash): `crit_chance_pct` +2.5 · Nổ Bất Định (Wild Burst): `crit_damage_pct` +2.5 · Chớp Thời Cơ (Seize the Flicker): `crit_chance_pct` +1.5, `accuracy_pct` +2.0
- **Effects:**
  - **Major: Bất Định Bạo Phát (Uncertain Flash).** Your hits have a 25% chance to deal +30% crit damage and grant +6% crit chance for 3 s (once per 1.5 s).
  - Minor: Mũi Lạ (Odd Angle). +6% crit chance.
  - Minor: Sắc Bất Ngờ (Sudden Bite). +15% crit damage.

### 3. Loạn Thế Địch (Disrupting Order)
- **Small:** `accuracy_pct` +2.0 · `art_speed_pct` +1.5
- **Stat notables:** Phá Nhịp Địch (Break Foe Rhythm): `accuracy_pct` +2.5 · Lệch Thế (Off-Balance): `art_speed_pct` +2.5 · Ảo Ảnh Chiêu (Feint Cast): `evade_pct` +1.5, `crit_chance_pct` +2.0
- **Effects:**
  - **Major: Làm Lệch Quỹ Đạo (Derail the Orbit).** When you evade or crit, inflict Off Guard on the foe for 1 s and Blinded for 2 s (once per 2 s).
  - Minor: Nhiễu Tầm Nhìn (Blur the Eye). Your hits inflict 1 Fogged stack for 3 s (once per 1.5 s).
  - Minor: Bắt Sơ Hở (Catch the Slip). +10% accuracy.

### 4. Phong Hóa Vô Định (Wind of Chance)
- **Small:** `co_duyen_pct` +2.0 · `escape_pct` +1.5
- **Stat notables:** Gặp Duyên Lạ (Strange Fortune): `co_duyen_pct` +2.5 · Thoát Thân Nhanh (Slip the Net): `escape_pct` +2.5 · Gió Đổi Chiều (Turning Wind): `evade_pct` +2.0, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Gió Đổi Chiều (Turning Wind).** When you evade an attack, gain +12% art speed and +12% basic speed for 3 s (once per 2 s).
  - Minor: Duyên Bất Ngờ (Unexpected Boon). +12% cơ duyên.
  - Minor: Thoát Trong Chớp Mắt (Vanish in a Blink). +12% escape.

### 5. Vô Tướng Hoàn (Formless Cycle)
- **Small:** `basic_speed_pct` +1.5 · `crit_chance_pct` +2.0
- **Stat notables:** Không Định Hình (No Fixed Form): `evade_pct` +2.5 · Xoay Vần Nhanh (Swift Turn): `art_speed_pct` +2.5 · Biến Khôn Lường (Fathomless Shift): `crit_damage_pct` +2.0, `co_duyen_pct` +1.5
- **Effects:**
  - **Major: Vô Tướng Biến Ảo (Formless Shifting).** Every 4th hit or art grants 1 Wind buff stack and a 25% chance to trigger a free flicker hit (c_trig 0.35, once per 1.5 s).
  - Minor: Nhịp Lạ (Unfixed Tempo). +8% art speed.
  - Minor: Ngộ Đạo Trong Biến Động (Glimpse in Flux). +4% cultivation speed.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Vạn Biến Vô Định Thân (Ten-Thousand-Shift Body)** | keystone | Your evade rolls are checked twice and every evade restores 2% max linh lực (once per 1.5 s). | Your block rating is set to 0 | Biến Nhuận |
| **Bất Định Thần Kích (Uncertain God-Strike)** | keystone | Your crits have a 35% chance to trigger an extra flash hit (c_trig 0.45, once per 1 s) and inflict Off Guard. | Your defense is reduced by 15% | Ngẫu Nhiên Kích |
| **Phá Quy Tắc Vô Thường (Shatter Rigid Law)** | keystone | Hits against Off Guard or Blinded foes ignore block and deal +25% damage. | Your ward shields have 20% less maximum capacity | Loạn Thế Địch |

## Rivalries & Synergies

- **Rival:** `bat_dinh` (*Ten-Thousand-Shift Body*) vs `thien_chuc` (*Nine-Heaven Celestial Loom*).
- **Rival:** `bat_dinh` (*Ten-Thousand-Shift Body*) vs `khai_thien` (*Heaven-and-Earth Cleaving Axe*).
- **Synergies:** Swing between high-evade and high-crit windows while throwing rigid foes off guard.

## World Trial

- **`ev_dao_trial_bat_dinh`** (`on_fight_end` at `wilds`, `ruin`, `market`): Xúc Xắc Đồng tự xoay giữa bụi chiến trường. Offers Glimpse (`bat_dinh`), Resonance (+1 tree point), Dao Slip (`bat_dinh`), or a quiet departure.
