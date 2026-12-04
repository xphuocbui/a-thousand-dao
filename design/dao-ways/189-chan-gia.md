# 189 · Chân Giả Đạo · *Chân Giả Tương Hoán* (Way of Truth & Falsehood)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_chan_gia`
> **Road:** Chân Giả Lộ (`evade_pct` +2.0)
> **Theme stats:** `evade_pct`, `accuracy_pct`, `crit_chance_pct`, `crit_damage_pct`, `stealth`, `resist_pen_pct`, `attack_pct`, `timer_resist_pct`

## Build directions

1. **Shattering Mirror Decoys.** Open fights with Phantom Decoys and punish every struck decoy with free counter-hits.
2. **Falsehood Made Real.** Turn evaded attacks into guaranteed true-strike follow-ups while blinding attackers when you evade.
3. **True-Form Ambush.** Inflict Blinded and Off-Guard, then execute with +30% crit damage and block-ignoring true strikes.

## Facets

### 1. Huyễn Ảnh (Phantom Decoy)
- **Small:** `evade_pct` +1.5 · `stealth` +1.5
- **Stat notables:** Phân Thân (Split Shadow): `evade_pct` +2.5 · Ẩn Hình (Veiled Form): `stealth` +2.5 · Ảo Ảnh (Mirage Step): `evade_pct` +1.5, `timer_resist_pct` +1.5
- **Effects:**
  - **Major: Water-Moon Decoy (Thủy Nguyệt Phân Thân).** At fight start and every 14 s, spawn 1 Phantom Decoy (up to 1).
  - Minor: Elusive Step (Thân Pháp Hư Ảo). +6% evade.
  - Minor: Mirage Shroud (Ẩn Mình Trong Sương). +3 stealth.

### 2. Hoán Chân (Turning False Real)
- **Small:** `attack_pct` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Giả Thành Thật (False Made True): `attack_pct` +2.5 · Đánh Lệch Thành Trúng (True Follow-Up): `accuracy_pct` +2.5 · Hoán Ảnh (Swap Shadow): `crit_chance_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Shattered-Decoy Counter (Ảnh Toái Phản Kích).** Whenever a decoy is struck, fire a free counter hit (c_trig 0.35, once per 2 s).
  - Minor: Feint Strike (Chiêu Giả Đòn Thật). +8% attack.
  - Minor: Second Wind Strike (Bắt Hụt Thành Trúng). +10% accuracy.

### 3. Thật Hư (Truth & Void)
- **Small:** `accuracy_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Nhãn Lực Chân Thật (True Sight): `accuracy_pct` +2.5 · Xuyên Huyễn (Pierce Illusion): `resist_pen_pct` +2.5 · Phá Giả (Shatter Falsehood): `accuracy_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: True Sight Pierce (Chân Nhãn Phá Vọng).** +15% accuracy and +12% resistance penetration.
  - Minor: See Through Mirage (Nhìn Thấu Hư Ảnh). +12% accuracy.
  - Minor: Discernment (Thẩm Vấn Chân Giả). +10% resistance penetration.

### 4. Mê Hoặc (Bewilderment)
- **Small:** `evade_pct` +1.5 · `timer_resist_pct` +1.5
- **Stat notables:** Hoa Mắt (Dazzling Mirage): `evade_pct` +2.5 · Thoát Khỏi Ràng Buộc (Slip the Snare): `timer_resist_pct` +2.5 · Mê Ảnh (Confusing Step): `evade_pct` +1.5, `stealth` +1.5
- **Effects:**
  - **Major: Bewildering Mirage (Mê Tung Huyễn Bộ).** When you evade an attack, apply 1 Blinded stack to the attacker for 3 s (once per 2 s).
  - Minor: Veiling Mist (Sương Mù Che Mắt). Your crits apply 1 Off-Guard stack for 3 s (once per 3 s).
  - Minor: Slippery Shadow (Lẩn Tránh Khéo Léo). +10% timer resistance.

### 5. Bản Nguyên (True Origin)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +2.0
- **Stat notables:** Chí Mạng Chân Thật (True Crit): `crit_chance_pct` +2.0 · Bạo Kích Phá Vọng (Shattering Crit): `crit_damage_pct` +3.0 · Chân Thân Hiện Lộ (True Form Revealed): `crit_damage_pct` +2.0, `attack_pct` +1.5
- **Effects:**
  - **Major: True-Form Ambush (Chân Thân Nhất Kích).** Deal +18% more damage against Blinded or Off-Guard foes.
  - Minor: True Edge (Đòn Thật Sắc Bén). +12% crit damage.
  - Minor: Shadow Travel (Ẩn Thân Hành Tẩu). +10% escape chance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Shattering Mirror Decoy (Kính Hoa Thủy Nguyệt)** | keystone | Start each fight with 2 Phantom Decoys; whenever a decoy is struck, fire a free counter hit (c_trig 0.50) | Max health is reduced by 15% | Huyễn Ảnh |
| **Falsehood Made Real (Giả Tác Chân Thân)** | keystone | When your attack is evaded, immediately land a guaranteed true-strike follow-up (c_trig 0.45, once per 2 s) | Block rating is reduced by 15 | Hoán Chân |
| **Truth Pierces Illusion (Chân Nguyên Phá Huyễn)** | keystone | Hits against Blinded or Off-Guard foes gain +30% crit damage and ignore block | Damage dampening is reduced by 15% | Bản Nguyên |

## Rivalries & Synergies

- **Rival:** `chan_gia` (*Shattering Mirror Decoy*) vs `thai_so` (*First-Strike Origin Seal*) — deceptive mirror illusions vs pure primordial dawn strike.
- **Synergies:** Pairs naturally with evade-crit builds and decoy/illusion techniques.

## World Trial

- **`ev_dao_trial_chan_gia`** (`on_arrive` at `lake`, `ruin`, `mist_valley`): A still moonlit pool reflecting two phantom silhouettes executing different techniques beside you. Offers Glimpse (`chan_gia`), Resonance (+1 tree point), Dao Slip (`chan_gia`), or a calm departure.
