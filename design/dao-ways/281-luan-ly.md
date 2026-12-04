# 281 · Luân Lý Đạo · *Quy Củ Phương Viên* (Way of Order & Measure)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_luan_ly`
> **Road:** Quy Củ Lộ (`accuracy_pct` +2.0)
> **Theme stats:** `basic_speed_pct`, `art_speed_pct`, `accuracy_pct`, `defense_pct`, `dao_tam`, `block_rating`, `linh_luc_pct`, `attack_pct`

## Build directions

1. **Basic-Art-Basic Cadence.** Alternate basic hits and arts to prime +14% art damage, +20% basic follow-up damage, and compounding Cadence stacks.
2. **Measured Cost & Poise.** Reduce art linh lực costs after basic hits while maintaining high linh lực for +14% block rating.
3. **Censure of Chaos.** Punish enemy art casts with instant block boosts and timer advances.

## Facets

### 1. Tiết Độ (Measured Cadence)
- **Small:** `basic_speed_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Nhịp Chuẩn (True Tempo): `basic_speed_pct` +2.5 · Đo Lường (Measured Eye): `accuracy_pct` +2.5 · Điều Độ (Tempered Pace): `basic_speed_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Measured Cadence (Nhịp Điệu Chuẩn Mực).** Each basic hit primes your next art for +14% damage (lasts 5 s).
  - Minor: Cadence Beat (Đúng Nhịp). +8% basic speed.
  - Minor: No Misstep (Không Sai Sót). +10% accuracy.

### 2. Thứ Tự (Strict Sequence)
- **Small:** `art_speed_pct` +1.5 · `linh_luc_pct` +1.5
- **Stat notables:** Trước Sau Rõ Ràng (Clear Order): `art_speed_pct` +2.5 · Trình Tự Nghiêm Minh (Strict Sequence): `linh_luc_pct` +2.5 · Tuần Tự Tiến Bước (Step by Step): `art_speed_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Basic Before Art (Tiên Cơ Hậu Thuật).** Firing an art empowers your next basic hit with +20% damage and +12% accuracy.
  - Minor: Measured Cost (Tiết Kiệm Linh Lực). +8% cost reduction.
  - Minor: Ordered Form (Chỉnh Tề). +8% art speed.

### 3. Quân Bình (Balanced Scale)
- **Small:** `defense_pct` +1.5 · `block_rating` +1.5
- **Stat notables:** Thăng Bằng (Even Scale): `defense_pct` +2.5 · Đứng Vững (Steady Footing): `block_rating` +2.5 · Trung Dung (Golden Mean): `defense_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Balanced Scale (Thiên Bình Định Thế).** While above 50% linh lực, gain +14% block rating.
  - Minor: Poised Stance (Vững Chãi). +10% resist.
  - Minor: Timely Parry (Đỡ Đúng Lúc). +10% block rating.

### 4. Phạm Quy (Sanction of Excess)
- **Small:** `attack_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Trừng Trị Hỗn Loạn (Punish Chaos): `attack_pct` +2.5 · Đạo Tâm Vững Vàng (Ordered Heart): `dao_tam` +2.5 · Nghiêm Phạt (Stern Sanction): `attack_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Sanction of Excess (Trừng Phạt Loạn Thế).** When the foe fires an art, gain +12% block for 4 s and advance your next timer by 0.4 s (once per 3 s).
  - Minor: Strict Rule (Kỷ Cương). +8% damage.
  - Minor: Study of Measure (Đọc Sách Giữ Lễ). Gain +10% mission income from sect duties.

### 5. Chính Đạo (Upright Doctrine)
- **Small:** `accuracy_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Chính Tâm (Upright Heart): `dao_tam` +2.5 · Quang Minh Chính Đại (Open & Upright): `accuracy_pct` +2.5 · Kiên Định Quy Tắc (Hold the Rule): `defense_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Upright Cycle (Chính Đạo Tuần Hoàn).** Every 4 alternating actions (basic/art) restore 6% max linh lực.
  - Minor: Calm Measure (Tâm Tĩnh). +10% timer resistance.
  - Minor: Exact Strike (Chính Xác). +8% accuracy.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Unbroken Cadence (Tiết Tấu Bất Loạn)** | keystone | Alternating basic hits and arts builds Cadence (cap 6), each granting +5% damage and +4% accuracy | Your crit damage is reduced by 20% | Tiết Độ |
| **One Basic, One Art (Nhất Khởi Nhất Thuật)** | keystone | After a basic hit, your next art costs 25% less linh lực and deals +22% damage | Your basic speed is reduced by 15% | Thứ Tự |
| **Censure of Chaos (Truất Loạn Quy Củ)** | keystone | When the foe fires an art, gain +15% block for 4 s and advance your next timer by 0.6 s (once per 2 s) | Your evade is reduced by 12% | Phạm Quy |

## Rivalries & Synergies

- **Rival:** `luan_ly` (*Unbroken Cadence*) vs `hoa_giai` (*Peaceful Dissolution*) — strict rhythmic structure vs peaceful non-contention.
- **Synergies:** Works well with balanced martial-art hybrids that weave basic strikes between mid-cost arts.

## World Trial

- **`ev_dao_trial_luan_ly`** (`on_breakthrough` at `sect`, `shrine`, `city`): A hovering jade square and compass tapping out an even, unhurried rhythm. Offers Glimpse (`luan_ly`), Resonance (+1 tree point), Dao Slip (`luan_ly`), or a quiet departure.
