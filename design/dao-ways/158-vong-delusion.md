# 158 · Vọng Đạo · *Huyễn Mộng Điên Đảo* (Way of Waking Dream & Delusion)

> **Category:** `soul` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_vong_delusion`
> **Road:** Mộng Vọng Lộ (`evade_pct` +2.0)
> **Theme stats:** `evade_pct`, `x_soul`, `crit_chance_pct`, `status_duration_pct`, `stealth`, `accuracy_pct`, `soul_res_pct`, `art_speed_pct`

## Build directions

1. **Phantom Decoy.** Conjure decoys at fight start and on pulse to absorb hits, trigger Veiled, and fire soul counter-hits.
2. **Feint & Off-Guard.** Turn decoy hits and evasions into Off-Guard windows for guaranteed block-ignoring crits.
3. **Dream Fog & Charm.** Cloud enemy accuracy with Fogged and punish bewildered foes with Charmed.

## Facets

### 1. Huyễn Ảnh (Phantom Mirror)
- **Small:** `evade_pct` +1.5 · `stealth` +1.5
- **Stat notables:** Kính Hoa (Mirror Flower): `evade_pct` +2.5 · Thủy Nguyệt (Water Moon): `stealth` +2.5 · Ảnh Phân Thân (Shadow Split): `evade_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Phantom Decoy (Huyễn Ảnh Thế Thân).** At fight start and every 12 s, conjure a phantom decoy (12% max health) that absorbs an incoming hit.
  - Minor: Faint Mirage (Bóng Mờ). +6% evade.
  - Minor: Dream Veil (Ẩn Mình Trong Mộng). +10 stealth.

### 2. Hư Thực (Feint and Truth)
- **Small:** `crit_chance_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Giả Công Chân Kích (Feint Strike): `crit_chance_pct` +2.5 · Điểm Sơ Hở (Spot the Flaw): `accuracy_pct` +2.5 · Đảo Ngược Hư Thực (Invert Reality): `crit_chance_pct` +1.5, `x_soul` +1.5
- **Effects:**
  - **Major: Feint Exposes Flaw (Hư Thực Tương Sinh).** When your decoy is struck or you evade, apply Off-Guard to the foe for 3 s (once per 3 s) and gain +12% crit chance for 3 s.
  - Minor: False Swing (Đòn Hư). +5% crit chance.
  - Minor: Find the Opening (Nhìn Khe). +10% accuracy.

### 3. Mê Sương (Dream Mist)
- **Small:** `status_duration_pct` +1.5 · `x_soul` +1.5
- **Stat notables:** Sương Mộng (Dream Haze): `status_duration_pct` +2.5 · Mê Hồn Khí (Bewildering Qi): `x_soul` +2.5 · Mù Mịt (Veiled Horizon): `status_duration_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Bewildering Dream Fog (Mê Vụ Tỏa Hồn).** Your arts apply Fogged for 3 s (once per 5 s), reducing enemy accuracy.
  - Minor: Lingering Dream (Khói Mộng Dài). +12% status duration.
  - Minor: Dream Soul (Hồn Ảnh). +8% soul damage.

### 4. Mộng Điệp (Butterfly Dream)
- **Small:** `art_speed_pct` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Cánh Bướm (Butterfly Wing): `art_speed_pct` +2.5 · Mộng Trong Mộng (Dream Within Dream): `soul_res_pct` +2.5 · Phiêu Diêu (Drifting Reverie): `art_speed_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Butterfly Dream Shift (Trang Chu Mộng Điệp).** When your decoy is struck, immediately loose a counter soul-hit (`c_trig` 0.4, once per 2 s).
  - Minor: Dream Swiftness (Thi Triển Nhanh). +8% art speed.
  - Minor: Lucid Resistance (Kháng Ác Mộng). +10% soul resistance.

### 5. Hoang Tưởng (Waking Phantasm)
- **Small:** `x_soul` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Ảo Giác Điên Đảo (Inverted Mirage): `x_soul` +2.5 · Mộng Kích (Dream-Edge): `crit_chance_pct` +2.0, `accuracy_pct` +1.5 · Vọng Tưởng (Phantasm): `stealth` +1.5, `status_duration_pct` +1.5
- **Effects:**
  - **Major: Phantasm Shatters Mind (Vọng Cảnh Phá Tâm).** Against foes with Off-Guard or Fogged, your hits deal +18% more damage and apply 1 Charmed stack for 2 s (once per 6 s).
  - Minor: Strike the Shadow (Đâm Bóng). +8% soul damage.
  - Minor: Dream-Walk (Mộng Du Tầm Bảo). +8% encounter luck.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Hundred Phantom Mirrors (Thiên Huyễn Bách Ảnh)** | keystone | Phantom Decoy refreshes every 8 s instead of 12 s and grants Veiled for 2 s when shattered | Your max health is reduced by 12% | Huyễn Ảnh |
| **Truth and Illusion Indistinguishable (Chân Giả Nan Biện)** | keystone | Your crits against Off-Guard foes ignore block and deal +25% crit damage | Your defense is reduced by 12% | Hư Thực |
| **Great Dream of a Thousand Autumns (Đại Mộng Thiên Thu)** | keystone | Foes afflicted by Fogged or Charmed deal 15% less damage to you and suffer +15% status duration | Your healing received is reduced by 15% | Mê Sương |

## Rivalries & Synergies

- **Rival:** `nghi` (*All Appearances Are Hollow*) vs `vong_delusion` (*Truth and Illusion Indistinguishable*) — piercing scrutiny vs waking dream illusion.
- **Synergies:** Pairs naturally with evade, crit-soul, and status-control builds.

## World Trial

- **`ev_dao_trial_vong_delusion`** (`on_arrive` at `secret_realm`, `forest`, `ruin`): A mist-shrouded pool reflecting fireflies flying upward from the depths. Offers Glimpse (`vong_delusion`), Resonance (+1 tree point), Dao Slip (`vong_delusion`), or a quiet departure.
