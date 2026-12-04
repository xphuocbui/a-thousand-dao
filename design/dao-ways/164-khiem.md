# 164 · Khiêm Đạo · *Thượng Thiện Nhược Thủy* (Way of Deep Humility)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_khiem`
> **Road:** Khiêm Hòa Lộ (`block_rating` +2.0)
> **Theme stats:** `block_rating`, `defense_pct`, `art_cost_pct`, `linh_luc_regen_pct`, `resist_pct`, `status_resist_pct`, `ngo_tinh`, `dao_tam`

## Build directions

1. **Spike-Dampening Poise.** Cap incoming single-hit damage at 22% max health and layer damage dampening to neutralize burst assassins.
2. **Frugal Endless Flow.** Stack art cost reductions and linh lực regeneration so you never run dry in prolonged duels.
3. **Yield-and-Counter.** Block or absorb overextended attacks to trigger measured counter-hits and art speed surges.

## Facets

### 1. Nhu Hòa (Soft Yielding)
- **Small:** `defense_pct` +2.0 · `status_resist_pct` +3.0
- **Stat notables:** Lấy Nhu Thắng Cương (Soft Overcomes Hard): `defense_pct` +3.0 · Hòa Khí (Harmonious Breath): `status_resist_pct` +5.0 · Thuận Thế (Yield to Force): `defense_pct` +2.0, `block_rating` +4.0
- **Effects:**
  - **Major: Softness Absorbs Force (Nhu Hòa Hóa Kình).** Reduce incoming damage by 10% and cap single-hit damage at 28% of your max health.
  - Minor: Gentle Pace (Dịu Nhịp). Reduce incoming damage by 6%.
  - Minor: Keep Harmony (Giữ Hòa). +8% all resistances.

### 2. Tiết Kiệm (Frugal Arts)
- **Small:** `art_cost_pct` +2.0 · `linh_luc_regen_pct` +1.5
- **Stat notables:** Ít Mà Tinh (Less Is Refined): `art_cost_pct` +2.5 · Dòng Chảy Nhỏ (Quiet Stream): `linh_luc_regen_pct` +2.5 · Không Phí Phạm (Waste Nothing): `art_cost_pct` +1.5, `ngo_tinh` +1.5
- **Effects:**
  - **Major: Frugal Stream Never Runs Dry (Tế Lưu Bất Kiệt).** Reduce art linh lực costs by 14% and gain +12% linh lực regeneration.
  - Minor: Conserve Qi (Tiết Khí). Reduce art linh lực costs by 8%.
  - Minor: Steady Trickle (Nhỏ Giọt). +10% linh lực regeneration.

### 3. Hậu Phát (Striking After)
- **Small:** `block_rating` +1.5 · `defense_pct` +1.0
- **Stat notables:** Nhường Ba Chiêu (Yield Three Moves): `block_rating` +2.5 · Đợi Địch Hở (Wait for the Opening): `block_rating` +1.5, `resist_pct` +1.5 · Phản Thủ (Measured Riposte): `defense_pct` +2.0, `dao_tam` +1.0
- **Effects:**
  - **Major: Yield First, Arrive First (Hậu Phát Tiên Chí).** When you block an attack, unleash a measured counter-hit (c_trig 0.45, once per 1.5 s).
  - Minor: Catch the Blow (Đón Lực). +8 block rating.
  - Minor: Spot the Flaw (Nhìn Kẽ Hở). After blocking, gain +12% accuracy for 3 s.

### 4. Thiện Hạ (Low Ground)
- **Small:** `block_rating` +3.0 · `status_resist_pct` +3.0
- **Stat notables:** Chỗ Thấp Bình An (Safety in the Low Valley): `defense_pct` +2.5 · Không Tranh (Uncontending): `status_resist_pct` +5.0 · Nước Chảy Về Biển (Water Flows Low): `block_rating` +5.0
- **Effects:**
  - **Major: Low Ground Uncontending (Xử Hạ Bất Tranh).** Gain +10 block rating and +12% status resistance; when hit, gain 1 Water buff stack (once per 3 s).
  - Minor: Bow Low (Hạ Mình). +10% status resistance.
  - Minor: Even Temper (Bình Tĩnh). +8% all resistances.

### 5. Tĩnh Tu (Humble Steadiness)
- **Small:** `ngo_tinh` +1.5 · `dao_tam` +1.5
- **Stat notables:** Học Hỏi Không Ngừng (Endless Learning): `ngo_tinh` +2.5 · Lòng Khiêm Tốn (Humble Heart): `dao_tam` +2.5 · Bền Bỉ Từng Bước (Step by Step): `ngo_tinh` +1.5, `linh_luc_regen_pct` +1.5
- **Effects:**
  - **Major: Humility Receives Benefit (Khiêm Tốn Thụ Ích).** Gain +10% all resistances; every 5 s, restore 2% max linh lực.
  - Minor: Heed Counsel (Nghe Lời Khuyên). +4% breakthrough chance.
  - Minor: Slow and Sure (Chậm Mà Vững). +4% cultivation speed.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Great Skill Appears Clumsy (Đại Xảo Nhược Chuyết)** | keystone | Single hits cannot deal more than 22% of your max health and incoming damage is dampened by 12% | Your crit chance is reduced by 8% | Nhu Hòa |
| **A Thin Stream Flows Far (Tế Thủy Trường Lưu)** | keystone | Reduce art linh lực costs by 20% and gain +18% linh lực regeneration | Your opening haste is reduced by 12% | Tiết Kiệm |
| **Yield First, Strike Last (Hậu Phát Chế Nhân)** | keystone | When you block or take a hit, unleash a counter-hit (c_trig 0.50, once per 1.5 s) and gain +10% art speed for 3 s | Your basic attack speed is reduced by 10% | Hậu Phát |

## Rivalries & Synergies

- **Rival:** `ngao` (*Rather Break Than Bow*) vs `khiem` (*Great Skill Appears Clumsy*) — unyielding pride vs humble yielding.
- **Synergies:** Pairs naturally with block-based defense Ways, Water-element control, and steady art-cycling builds.

## World Trial

- **`ev_dao_trial_khiem`** (`on_discover` at `sect`, `town`, `river`): A mirror-still low valley pool fed by a hundred mountain streams, beside a boulder inscribed *"Dwell low, contend not."* Offers Glimpse (`khiem`), Resonance (+1 tree point), Dao Slip (`khiem`), or a quiet departure.
