# 286 · Bản Nguyên Đạo · *Thái Sơ Bản Nguyên* (Way of Genesis Root)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_khoi_nguyen`
> **Road:** Thái Sơ Lộ (`basic_speed_pct` +2.0)
> **Theme stats:** `basic_speed_pct`, `art_speed_pct`, `attack_pct`, `khi_huyet_pct`, `linh_luc_pct`, `accuracy_pct`, `ngo_tinh`, `cultivation_speed_pct`

## Build directions

1. **Opening-Cycle Blitz.** Stack `opening_haste`, fight-start shields, and opening linh lực bursts to seize momentum in the first seconds of combat.
2. **Uncarved Basic Clarity.** Amplify `basic_coef` and `accuracy_pct` so fundamental strikes hit hard and never miss.
3. **First-Three-Arts Burst.** Pair *Dawn of the First Breath* (+40% opening haste, +25% damage on first 3 arts) with *Fountainhead of Arts* to end fights early.

## Facets

### 1. Sơ Khai (Primordial Dawn)
- **Small:** `basic_speed_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Ánh Bình Minh Đầu (First Dawn): `basic_speed_pct` +2.5 · Khởi Thủ Thần Tốc (Opening Surge): `art_speed_pct` +2.5 · Tiên Phát Chế Nhân (Strike First): `basic_speed_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: First-Breath Surge (Thái Sơ Tiên Phát).** At fight start, gain +25% opening haste.
  - Minor: Genesis Quick Start (Nhanh Tay). +8% basic speed.
  - Minor: First Cast (Khởi Thuật). +8% art speed.

### 2. Căn Bản (Uncarved Root)
- **Small:** `attack_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Gốc Rễ Vững Chắc (Deep Root): `attack_pct` +2.5 · Đường Quyền Thuần Nhất (Pure Strike): `accuracy_pct` +2.5 · Công Phu Căn Cơ (Solid Grounding): `attack_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Pure Foundation (Căn Cơ Thuần Hậu).** Your basic hits deal +14% base coefficient damage and +8% accuracy.
  - Minor: Root Form (Chiêu Cơ Bản). +8% damage.
  - Minor: Clear Target (Đánh Trúng Đích). +10% accuracy.

### 3. Thanh Trực (Pure Clarity)
- **Small:** `ngo_tinh` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Sáng Suốt Ban Đầu (First Clarity): `ngo_tinh` +2.5 · Tu Hành Thuận Đạo (Natural Growth): `cultivation_speed_pct` +2.5 · Thông Suốt Căn Nguyên (Root Insight): `ngo_tinh` +1.5, `linh_luc_pct` +1.5
- **Effects:**
  - **Major: Genesis Clarity (Minh Triết Bản Nguyên).** At fight start, gain +12% damage and +12% accuracy for 8 s.
  - Minor: Bright Aptitude (Tư Chất Sáng). +10% accuracy.
  - Minor: Root Meditation (Tĩnh Tâm Ngộ Đạo). +3% cultivation speed.

### 4. Nguyên Khí (Genesis Breath)
- **Small:** `khi_huyet_pct` +1.5 · `linh_luc_pct` +1.5
- **Stat notables:** Khí Huyết Nguyên Sơ (Primal Blood): `khi_huyet_pct` +2.5 · Linh Khí Sung Mãn (Full Spirit): `linh_luc_pct` +2.5 · Sinh Lực Ban Sơ (First Vitality): `khi_huyet_pct` +1.5, `linh_luc_pct` +1.5
- **Effects:**
  - **Major: Genesis Shield (Nguyên Khí Hộ Thân).** At fight start, gain a 10% max HP shield.
  - Minor: Hale Body (Thân Khỏe). +8% heal taken.
  - Minor: Full Dantian (Đạo Nguyên Sung Mãn). +8% linh lực regen.

### 5. Vạn Khởi (Fountainhead)
- **Small:** `art_speed_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Muôn Nẻo Khởi Đầu (Thousand Starts): `art_speed_pct` +2.5 · Khí Thế Ban Đầu (Opening Might): `attack_pct` +2.5 · Đầu Xuôi Đuôi Lọt (Clean Opening): `basic_speed_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Fountainhead of Arts (Vạn Pháp Chi Nguyên).** At fight start, restore 10% max linh lực and gain +10% art speed for 5 s.
  - Minor: Swift Opening (Khởi Pháp Nhanh). +8% art speed.
  - Minor: Root Study (Truyền Thừa Căn Bản). +2% cultivation speed.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Dawn of the First Breath (Thái Sơ Khai Nguyên)** | keystone | At fight start, gain +40% opening haste; your first 3 arts deal +25% damage | Your status resistance is reduced by 15% | Sơ Khai |
| **Uncarved Foundation (Phản Phác Quy Chân)** | keystone | Gain +18% basic hit coefficient, +15% accuracy, and +12% damage | Your art speed is reduced by 12% | Căn Bản |
| **Genesis Reservoir (Nguyên Khí Tràn Đầy)** | keystone | At fight start, gain a 14% max HP shield and +20% opening haste | Your crit damage is reduced by 15% | Nguyên Khí |

## Rivalries & Synergies

- **Rival:** `hu_vo` (*Void-Quench Extinguish*) vs `khoi_nguyen` (*Dawn of the First Breath*) — nullifying void vs primordial opening surge.
- **Synergies:** Ideal opener for fast-kill burst builds and basic-attack focused martial paths.

## World Trial

- **`ev_dao_trial_khoi_nguyen`** (`on_arrive` at `shrine`, `sect`, `herb_valley`): An unadorned three-legged bronze tripod radiating pure primordial qi. Offers Glimpse (`khoi_nguyen`), Resonance (+1 tree point), Dao Slip (`khoi_nguyen`), or a quiet departure.
