# 264 · Vấn Hỏi Đạo · *Thiên Vấn Cầu Chân* (Way of Relentless Inquiry)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_van_hoi`
> **Road:** Vấn Đạo Lộ (`ngo_tinh` +2.0)
> **Theme stats:** `ngo_tinh`, `accuracy_pct`, `evade_pct`, `pierce_pct`, `resist_pen_pct`, `art_speed_pct`, `than_thuc_pct`, `crit_chance_pct`

## Build directions

1. **Inquiry Stacking.** Observe every enemy art to build Inquiry stacks, scaling evade and accuracy as the duel unfolds.
2. **Exposed Dissection.** Evade enemy strikes to inflict Exposed, then exploit Exposed targets for bonus penetration, damage, and linh lực recovery.
3. **Guaranteed Answer.** Reach 6 Inquiry stacks to unleash a guaranteed-crit art before cycling back to 2 stacks.

## Facets

### 1. Quan Sát (Keen Observation)
- **Small:** `accuracy_pct` +1.5 · `evade_pct` +1.5
- **Stat notables:** Soi Chiêu (Read the Move): `accuracy_pct` +2.5 · Đoán Thế (Anticipate Form): `evade_pct` +2.5 · Tĩnh Nhãn (Still Eye): `accuracy_pct` +1.5, `than_thuc_pct` +1.5
- **Effects:**
  - **Major: Pattern Dissection (Thức Chiêu Phá Thế).** Each time the enemy fires an art, gain 1 Inquiry stack (cap 6), granting +3% evade and +4% accuracy per stack.
  - Minor: Note the Cadence (Ghi Nhớ Nhịp Điệu). +8% accuracy.
  - Minor: Marginalia (Đọc Sách Cổ). +2 comprehension for learning and mastering techniques.

### 2. Phản Biện (Cross-Examination)
- **Small:** `pierce_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Chất Vấn (Sharp Question): `pierce_pct` +2.5 · Vặn Thế (Counter-Thesis): `resist_pen_pct` +2.5 · Tìm Kẽ Hở (Find the Flaw): `pierce_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Unanswered Question (Vấn Đáp Vô Song).** When you evade an enemy attack, apply 1 Exposed stack for 4 s and gain +12% armor penetration for 4 s (once per 2 s).
  - Minor: Spot the Slip (Bắt Lỗi). +10% armor penetration.
  - Minor: Strike the Gap (Đánh Vào Điểm Yếu). +8% pierce.

### 3. Suy Luận (Deductive Chain)
- **Small:** `ngo_tinh` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Lý Mạch (Thread of Reason): `art_speed_pct` +2.5 · Minh Biện (Lucid Mind): `ngo_tinh` +2.5 · Thông Suốt (Clear Inference): `art_speed_pct` +1.5, `than_thuc_pct` +1.5
- **Effects:**
  - **Major: Deductive Surge (Liên Hoàn Suy Diễn).** Every 3 Inquiry stacks gained grant +10% art speed and +10% crit chance for 5 s.
  - Minor: Incisive Deduction (Nhanh Trí). +8% art speed.
  - Minor: Quiet Study (Tĩnh Tâm Suy Nghĩ). +4% cultivation speed from clearer comprehension.

### 4. Nghi Vấn (Constructive Doubt)
- **Small:** `evade_pct` +1.5 · `than_thuc_pct` +1.5
- **Stat notables:** Nghi Thế (Doubt the Stance): `evade_pct` +2.5 · Thần Thức Sắc (Probing Spirit): `than_thuc_pct` +2.5 · Tránh Thực (Avoid the Solid): `evade_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Self-Questioning Clarity (Vấn Tâm Tự Minh).** Your hits against Exposed foes deal +15% more damage and restore 2% max linh lực (once per 1.5 s).
  - Minor: Side-Glance (Nghiêng Bước). +5% evade.
  - Minor: Probe Depth (Dò Xét). +10% soul sense.

### 5. Cầu Chân (Seeking Truth)
- **Small:** `crit_chance_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Chạm Gốc (Touch the Core): `crit_chance_pct` +2.5 · Chuẩn Xác (Exact Answer): `accuracy_pct` +2.5 · Phá Mê (Dispel Doubt): `resist_pen_pct` +1.5, `ngo_tinh` +1.5
- **Effects:**
  - **Major: One Question Shatters Illusion (Nhất Vấn Phá Mê).** At 6 Inquiry stacks, your next art hit is a guaranteed crit and deals +25% more damage, resetting Inquiry to 2.
  - Minor: On the Mark (Đúng Trọng Tâm). +6% crit chance.
  - Minor: Field Notes (Ghi Chép Đạo Lộ). Grants bonus insight when discovering ruins and bestiary entries.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ten Thousand Questions Read Every Art (Thiên Vấn Vạn Chiêu)** | keystone | Double the evade and accuracy bonuses from Inquiry stacks, and start every fight with 2 Inquiry stacks | Your block rating is reduced by 25% | Quan Sát |
| **Refute the Formless (Biện Phá Hư Không)** | keystone | When the enemy fires an art, immediately fire a free counter-probe hit (`c_trig` 0.40, once per 2 s) that applies Exposed | Your max health is reduced by 10% | Phản Biện |
| **The Singular Answer (Chân Lý Duy Nhất)** | keystone | Your hits gain +25% pierce and +20% armor penetration against enemies with Exposed or Off-Guard | You deal 12% less damage during the first 3 seconds of combat | Cầu Chân |

## Rivalries & Synergies

- **Rival:** `van_hoi` (*Ten Thousand Questions Read Every Art*) vs `quy_an` (*Vanish Into the Vale*) — relentless dissection vs vanishing without a trace.
- **Synergies:** Thrives against art-spamming casters and pairs cleanly with evade-counter and crit-linh lực setups.

## World Trial

- **`ev_dao_trial_van_hoi`** (`on_discover` at `ruin`, `sect`, `pavilion`): A black stone stele crowded with unanswered questions in an abandoned archive. Offers Glimpse (`van_hoi`), Resonance (+1 tree point), Dao Slip (`van_hoi`), or a quiet departure.
