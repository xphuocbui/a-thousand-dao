# 240 · Thần Niệm Đạo · *Thần Niệm Vô Tướng* (Way of Divine Thought)

> **Category:** `soul` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_than_niem`
> **Road:** Thần Niệm Lộ (`than_thuc_pct` +2.0)
> **Theme stats:** `than_thuc_pct`, `x_soul`, `accuracy_pct`, `pierce_pct`, `art_speed_pct`, `crit_chance_pct`, `than_thuc_cost_pct`, `ngo_tinh`

## Build directions

1. **Opening Thought-Blitz.** Combine `+30%` opening haste, guaranteed opening art crits, and `Exposed` on fight start to overwhelm foes in the opening seconds.
2. **Ward-Piercing Probes.** Stack `pierce_pct`, `accuracy_pct`, and block-ignoring soul hits to cut through stealth, evade, and warded defenders.
3. **Volley Cadence.** Fire rapid arts to trigger free soul probe hits every 3 arts while ramping permanent fight-long art speed and soul damage.

## Facets

### 1. Linh Giác (Keen Perception)
- **Small:** `accuracy_pct` +1.5 · `than_thuc_pct` +1.5
- **Stat notables:** Minh Sát (Clear Sight): `accuracy_pct` +2.5 · Thức Hải (Sea of Sense): `than_thuc_pct` +2.5 · Khám Phá (Pierce the Veil): `pierce_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Illusion-Piercing Gaze (Phá Huyễn Chân Nhãn).** On fight start, gain +25% accuracy and inflict Exposed for 5 s on the foe.
  - Minor: Keen Eye (Nhãn Lực). +14% accuracy.
  - Minor: Read Intent (Đọc Ý). When your attack is evaded, gain +18% accuracy for 4 s.

### 2. Tiên Niệm (Preemptive Thought)
- **Small:** `art_speed_pct` +1.5 · `x_soul` +1.5
- **Stat notables:** Tốc Niệm (Swift Thought): `art_speed_pct` +2.5 · Tiên Cơ (First Strike): `x_soul` +2.5 · Điện Quang (Thought Flash): `art_speed_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: First-Thought Strike (Nhất Niệm Tiên Phát).** Gain +30% opening haste for the first 4 s of battle and +18% soul damage on your opening hit.
  - Minor: Mental Cadence (Niệm Tốc). +10% art speed.
  - Minor: Spark of Thought (Khởi Niệm). On fight start, gain +12% critical chance for 5 s.

### 3. Xuyên Niệm (Mind-Piercing Probe)
- **Small:** `pierce_pct` +1.5 · `x_soul` +1.5
- **Stat notables:** Châm Thức (Sense Needle): `pierce_pct` +2.5 · Thấu Hồn (Soul Probe): `x_soul` +2.5 · Khoét Khe (Find the Seam): `pierce_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Sense-Piercing Lance (Thần Thức Xuyên Giáp).** Your soul hits gain +20% pierce and inflict 1 Off-Guard stack on critical hits (once per 2 s).
  - Minor: Hairline Crack (Khe Niệm). +10% pierce.
  - Minor: Razor Intuition (Trực Giác Bén). +8% critical chance.

### 4. Phân Niệm (Split Consciousness)
- **Small:** `than_thuc_pct` +1.5 · `than_thuc_cost_pct` +1.5
- **Stat notables:** Nhất Tâm Nhị Dụng (Twofold Mind): `than_thuc_pct` +2.5 · Tiết Thức (Frugal Sense): `than_thuc_cost_pct` +2.5 · Ngộ Đạo Tâm (Enlightened Focus): `ngo_tinh` +2.0, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Hundred-Thought Volley (Bách Niệm Tề Phát).** Every 3 arts you fire unleash a free soul probe hit (0.45x power) and reduce your next art's cost by 15%.
  - Minor: Effortless Focus (Nhẹ Thức). -10% divine sense cost.
  - Minor: Far-Wandering Sense (Thần Du Vạn Lý). +12% escape chance and +10% travel speed in the world.

### 5. Vô Tướng (Formless Projection)
- **Small:** `crit_chance_pct` +1.5 · `x_soul` +1.5
- **Stat notables:** Vô Ảnh (Shadowless): `crit_chance_pct` +2.5 · Thần Kích (Mind Strike): `x_soul` +2.5 · Khí Tượng (Thought Form): `than_thuc_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Thought-Forged Blade (Thần Niệm Hóa Kiếm).** Your soul hits deal +15% more damage against targets with Exposed or Off-Guard.
  - Minor: Thought Gleam (Ánh Niệm). +10% soul damage.
  - Minor: Silent Observation (Tĩnh Quán). Increases comprehension by +3 when studying techniques.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **One Thought Decides Heaven and Earth (Nhất Niệm Định Càn Khôn)** | keystone | Your opening art is guaranteed to crit, deals +30% more damage, and pierces 25% of enemy wards | Art speed drops by 10% after the first 6 s of battle | Tiên Niệm |
| **Unobstructed Divine Sense (Thần Thức Vô Ngại)** | keystone | Your soul hits ignore block and deal +18% more damage to enemies with any active ward | Max vitality is reduced by 10% | Xuyên Niệm |
| **Ten Thousand Thoughts as One (Vạn Niệm Quy Nhất)** | keystone | Every 4 arts fired grant +12% art speed and +10% soul damage for the rest of the fight (stacks up to 3 times) | Basic attack damage is reduced by 20% | Phân Niệm |

## Rivalries & Synergies

- **Rival:** `than_niem` (*One Thought Decides Heaven and Earth*) vs `bi_minh` (*Still Water Knows No Waves*) — explosive opening crit vs capped crit reflection.
- **Synergies:** Pairs naturally with divine-sense arts, high-art-speed casters, and anti-evade setups.

## World Trial

- **`ev_dao_trial_than_niem`** (`on_arrive` at `ruin`, `sect`, `mountain`): A blank white stele that fires a hundred invisible thought-blades into your mind-sea on contact. Offers Glimpse (`than_niem`), Resonance (+1 tree point), Dao Slip (`than_niem`), or a quiet departure.
