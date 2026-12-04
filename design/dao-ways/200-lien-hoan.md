# 200 · Liên Hoàn Đạo · *Liên Chiêu Bất Tuyệt* (Way of Unbroken Chains)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_lien_hoan`
> **Road:** Liên Hoàn Lộ (`art_speed_pct` +2.0)
> **Theme stats:** `art_speed_pct`, `art_cost_pct`, `basic_speed_pct`, `attack_pct`, `crit_chance_pct`, `linh_luc_regen_pct`, `accuracy_pct`, `linh_luc_on_crit_pct`

## Build directions

1. **Escalating Art Cadence.** Stack *Endless Art Chain* and *Nine-Turn Unbroken Chain* to accelerate every subsequent art and detonate on the 9th cast.
2. **Basic-to-Art Weave.** Trigger free follow-up hits with *Unstoppable Momentum* and *Momentum Pursuing Strike* while feeding linh lực back through *Circular Qi Flow*.
3. **Uninterruptible Tempo.** Lock out enemy art-delay and time-slow effects with *Gapless Flow* and *Gapless Eternal Chain*.

## Facets

### 1. Liên Chiêu (Back-to-Back Arts)
- **Small:** `art_speed_pct` +1.5 · `basic_speed_pct` +1.0
- **Stat notables:** Khởi Chiêu Nhanh (Quick Draw): `art_speed_pct` +2.5 · Nối Nhịp (Bridge the Beat): `basic_speed_pct` +2.5 · Song Liên (Twin Cadence): `art_speed_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Endless Art Chain (Liên Hoàn Bất Đoạn).** Each art you fire grants +7% art speed for 5 s (stacks up to 4 times).
  - Minor: Swift Hand (Nhanh Tay). +8% art speed.
  - Minor: Tail-to-Tip (Mũi Nối Đuôi). Basic hits grant +6% art speed for 2 s.

### 2. Thừa Thế (Riding Momentum)
- **Small:** `attack_pct` +1.5 · `crit_chance_pct` +1.0
- **Stat notables:** Thừa Thắng (Press the Edge): `attack_pct` +2.5 · Điểm Sát (Chain Crit): `crit_chance_pct` +2.0 · Đà Công (Rising Tempo): `attack_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Unstoppable Momentum (Thế Như Chẻ Tre).** Every 3rd art fired deals +25% more damage and triggers a free follow-up strike (`c_trig` 0.4).
  - Minor: Follow-Through (Đòn Nối). +10% basic attack coefficient.
  - Minor: Locked Rhythm (Nhắm Chuẩn). +10% accuracy.

### 3. Chuyển Khí (Seamless Qi Flow)
- **Small:** `art_cost_pct` +1.5 · `linh_luc_regen_pct` +1.5
- **Stat notables:** Tiết Khí (Trim the Cost): `art_cost_pct` +2.5 · Hồi Mạch (Swift Well): `linh_luc_regen_pct` +2.5 · Lưu Thông (Smooth Flow): `linh_luc_on_crit_pct` +2.0
- **Effects:**
  - **Major: Circular Qi Flow (Khí Tức Tương Liên).** Firing an art restores 2% max linh lực and grants +10% linh lực regen for 4 s.
  - Minor: Light Cast (Nhẹ Linh Lực). -8% art linh lực cost.
  - Minor: Quick Breath (Tụ Khí Nhanh). +8% linh lực on crit.

### 4. Trùng Điệp (Overlapping Cadence)
- **Small:** `crit_chance_pct` +1.5 · `art_speed_pct` +1.0
- **Stat notables:** Trùng Ảnh (Overlapping Shadow): `crit_chance_pct` +2.0 · Điệp Chiêu (Layered Form): `art_speed_pct` +2.5 · Liên Kích (Combo Strike): `basic_speed_pct` +1.5, `crit_chance_pct` +1.0
- **Effects:**
  - **Major: Echoing Art Cadence (Trùng Điệp Liên Ảnh).** When an art crits, gain +12% basic speed and +10% crit chance for 3 s.
  - Minor: Beat Skip (Vượt Nhịp). +5% crit chance.
  - Minor: Drilled Sequences (Luyện Chiêu Thuần Thục). +10% technique mastery speed.

### 5. Vô Gián (Unbroken Continuity)
- **Small:** `accuracy_pct` +1.5 · `art_cost_pct` +1.0
- **Stat notables:** Không Khe Hở (No Opening): `accuracy_pct` +2.5 · Liên Miên (Continuous Stream): `art_cost_pct` +2.0 · Bất Đình (Ceaseless Motion): `art_speed_pct` +1.5, `linh_luc_regen_pct` +1.5
- **Effects:**
  - **Major: Gapless Flow (Vô Gián Chi Thế).** Immune to art delay effects; every 5th art fired cleanses 1 debuff.
  - Minor: Steady Cadence (Chống Ngắt Nhịp). +12% timer resistance.
  - Minor: Lead the Flow (Dẫn Khí). +8% linh lực regeneration.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Nine-Turn Unbroken Chain (Cửu Chuyển Liên Hoàn)** | keystone | Art combo stacks up to 9 times; at 9 stacks, the next art deals +45% more damage and resets stacks | Art cost +10% on first cast | Liên Chiêu |
| **Momentum Pursuing Strike (Thừa Thắng Truy Kích)** | keystone | Every art fired triggers a guaranteed free basic follow-up hit (`c_trig` 0.45, once per 1.2 s) | Your evasion is reduced by 12% | Thừa Thế |
| **Gapless Eternal Chain (Vô Khích Chi Liên)** | keystone | Art cooldowns snap cleanly to pulses and art speed cannot be slowed below +0% | Your max ward shield capacity is reduced by 15% | Vô Gián |

## Rivalries & Synergies

- **Rival:** `lien_hoan` (*Nine-Turn Unbroken Chain*) vs `luu_truyen` (*Fragrance Enduring Ten Thousand Ages*) — relentless rapid-fire cadence vs slow, unshakeable endurance.
- **Synergies:** Pairs naturally with `huyen_mon` for opening-gate haste and `cham_needle` for rapid basic-hit weaving.

## World Trial

- **`ev_dao_trial_lien_hoan`** (`on_discover` at `sect`, `ruin`, `city`): Nine interlocking jade rings hovering in an ancient corridor, chiming in unbroken cadence. Offers Glimpse (`lien_hoan`), Resonance (+1 tree point), Dao Slip (`lien_hoan`), or a quiet departure.
