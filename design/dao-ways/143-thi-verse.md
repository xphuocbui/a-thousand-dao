# 143 · Thi Đạo · *Thi Vận Nhập Hồn* (Way of Inscribed Verse)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_thi_verse`
> **Road:** Thi Vận Lộ (`art_speed_pct` +2.0)
> **Theme stats:** `art_speed_pct`, `art_cost_pct`, `crit_chance_pct`, `crit_damage_pct`, `linh_luc_pct`, `linh_luc_regen_pct`, `ngo_tinh`, `dao_tam`

## Build directions

1. **Four-Line Stanza Cadence.** Cycle through 3 setup arts to crown the 4th art with +28% damage, bonus ink-stroke hit, and linh lực restoration.
2. **Metered Qi Economy.** Alternate art speed and linh lực cost reduction to sustain rapid art chains without running dry.
3. **Poem-Eye Execution.** Pair high art critical chance and critical damage with Exposed debuffs and closing-couplet finishers below 50% foe health.

## Facets

### 1. Tứ Cú (Four-Line Stanza)
- **Small:** `art_speed_pct` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Khởi Thừa (Opening Couple): `art_speed_pct` +2.5 · Chuyển Hợp (Turning Cadence): `crit_chance_pct` +2.0, `art_speed_pct` +1.0 · Vần Tứ (Fourth Rhyme): `crit_damage_pct` +2.5
- **Effects:**
  - **Major: Four-Line Cadence (Tứ Cú Điệp Vận).** Each art adds 1 Stanza count (cap 4); at 4 counts, consume them so that art deals +28% damage and restores 6% max linh lực.
  - Minor: Opening Brushstroke (Đề Thi Khởi Bút). +10% art speed during the first 6 s of combat.
  - Minor: Quatrain Beat (Nhịp Tứ Tuyệt). +8% art speed.

### 2. Bình Trắc (Tone & Meter)
- **Small:** `art_cost_pct` +1.5 · `linh_luc_pct` +1.5
- **Stat notables:** Bình Thanh (Level Tone): `art_cost_pct` +2.5 · Trắc Thanh (Oblique Tone): `linh_luc_regen_pct` +2.5 · Niêm Luật (Strict Meter): `linh_luc_pct` +2.0, `art_cost_pct` +1.5
- **Effects:**
  - **Major: Balanced Tone Meter (Bình Trắc Điều Khí).** Each art fired reduces the linh lực cost of your next art by 12% and grants +6% art speed for 3 s (stacks up to 2 times).
  - Minor: Light Cadence (Tiết Tấu Nhẹ). -8% art linh lực cost.
  - Minor: Graceful Echo (Dư Âm Thanh Nhã). +10% linh lực regeneration.

### 3. Nhãn Tự (Word-Eye Precision)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Điểm Nhãn (Dot the Eye): `crit_chance_pct` +2.5 · Chữ Vàng (Gilded Word): `crit_damage_pct` +2.5 · Luyện Tự (Forged Diction): `crit_chance_pct` +1.5, `ngo_tinh` +2.0
- **Effects:**
  - **Major: Poem-Eye Strike (Thi Nhãn Phá Đề).** Your arts gain +14% critical chance and +20% critical damage.
  - Minor: Pearl Diction (Tự Châu). +6% critical chance.
  - Minor: Sharp Ink Intent (Ý Bút Sắc). +12% critical damage.

### 4. Kỳ Vận (Inspired Rhyme)
- **Small:** `ngo_tinh` +1.5 · `dao_tam` +1.5
- **Stat notables:** Cảm Hứng (Poetic Spark): `ngo_tinh` +2.5 · Thi Tâm (Poet's Heart): `dao_tam` +2.5 · Vịnh Nguyệt (Ode to the Moon): `linh_luc_regen_pct` +2.0, `dao_tam` +1.5
- **Effects:**
  - **Major: Rhyme-Born Inspiration (Vịnh Khí Sinh Linh).** When you land a critical strike with an art, restore 4% max linh lực (once per 2 s).
  - Minor: Recital Nourishes Spirit (Ngâm Vịnh Dưỡng Thần). +8% max linh lực.
  - Minor: Verse Clears the Mind (Độc Thư Minh Tâm). Studying and comprehending new techniques grants +12% mastery progress.

### 5. Tuyệt Cú (Closing Couplet)
- **Small:** `crit_damage_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Kết Chương (Final Couplet): `crit_damage_pct` +2.5 · Đoạn Vận (Crowned Rhyme): `art_speed_pct` +2.5 · Lưu Hương (Lingering Verse): `linh_luc_pct` +2.0, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Heaven-Startling Couplet (Tuyệt Cú Kinh Thiên).** Arts against foes below 50% health deal +18% more damage.
  - Minor: Deep After-Rhyme (Hậu Vận Sâu). When a foe drops below 35% health, gain +12% art speed for 4 s (once per fight).
  - Minor: Sheathe the Brush (Thu Bút). +10% critical damage while above 70% linh lực.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Four Lines Complete the Poem (Tứ Cú Thành Chương)** | keystone | Every 4th art fires a bonus ink-stroke hit (`c_trig` 0.45) and grants +15% art speed for 4 s | Basic attacks deal 20% less damage | Tứ Cú |
| **One Word Settles Heaven and Earth (Nhất Tự Định Càn Khôn)** | keystone | Your art crits apply Exposed for 3 s (once per 4 s) and deal +20% critical damage | Art linh lực cost increases by 12% | Nhãn Tự |
| **Peerless Closing Couplet (Tuyệt Cú Vô Song)** | keystone | Arts against foes below 40% health deal +25% more damage and restore 4% max linh lực | Max health is reduced by 10% | Tuyệt Cú |

## Rivalries & Synergies

- **Rival:** `chiet_cat` (*One Cut Severs All Buffs*) vs `thi_verse` (*One Word Settles Heaven and Earth*) — surgical buff-stripping severance vs poetic art-crit crescendo.
- **Synergies:** Pairs well with fast-casting art builds and linh lực-hungry burst setups.

## World Trial

- **`ev_dao_trial_thi_verse`** (`on_discover` at `ruin`, `sect`, `city`): A moss-grown stone stele inscribed with three lines of a quatrain whose fourth line awaits completion. Offers Glimpse (`thi_verse`), Resonance (+1 tree point), Dao Slip (`thi_verse`), or a quiet departure.
