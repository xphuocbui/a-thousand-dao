# 215 · Kích Đạo · *Phương Thiên Hoành Kích* (Way of the Crescent Halberd)

> **Category:** `arms` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_kich_halberd`
> **Road:** Nguyệt Nha Lộ (`pierce_pct` +2.0)
> **Theme stats:** `attack_pct`, `pierce_pct`, `resist_pen_pct`, `accuracy_pct`, `block_rating`, `crit_damage_pct`, `basic_speed_pct`, `khi_huyet_pct`

## Build directions

1. **Armor-Hook Disarm.** Use every 2nd hit's *Crescent Armor Hook* to stack Hooked and Sundered, then trigger *Heavy-Plate Halberd Split* and *Soul-Hooking Crescent* to strip buffs and amplify follow-up damage.
2. **Sweep-and-Lunge Cadence.** Alternate odd sweeping hits (+15% ward bypass) with even lunging hits (+22% damage, +12% pierce, and block-ignoring penetration under *Sky-Piercing Halberd*).
3. **Cross-Guard Counter.** Anchor with *Halberd Cross-Parry* and *Overlord Halberd Momentum* to turn blocked blows into immediate crescent counter-thrusts.

## Facets

### 1. Nguyệt Nha (Crescent Hook)
- **Small:** `pierce_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Hoành Câu (Sideways Hook): `pierce_pct` +3.0 · Khóa Binh (Lock the Blade): `accuracy_pct` +3.0 · Bán Nguyệt (Half-Moon Edge): `attack_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Crescent Armor Hook (Nguyệt Nha Đoạt Giáp).** Every 2nd hit hooks the foe's armor, applying 1 Hooked stack and 1 Sundered stack for 4 s.
  - Minor: Shaft Snag (Móc Cán Kích). When your attack is blocked, apply 1 Off-Guard stack for 3 s (once per 1.5 s).
  - Minor: Crescent Bevel (Lưỡi Liềm Sắc). +10% armor penetration.

### 2. Trực Thứ (Halberd Lunge)
- **Small:** `attack_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Phá Trận (Break the Line): `attack_pct` +2.5 · Xuyên Tâm (Heart-Seeking Point): `pierce_pct` +2.5 · Trường Phong (Long-Reach Thrust): `attack_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Sweep-and-Lunge Cadence (Hoành Tảo Trực Thứ).** Odd hits sweep (+15% ward bypass); even hits lunge (+22% damage and +12% pierce for that hit).
  - Minor: Deep Lunge (Đâm Sâu). +8% pierce.
  - Minor: Long-Pole Reach (Thế Trường Binh). +10% accuracy.

### 3. Phá Giáp (Plate Cleave)
- **Small:** `resist_pen_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Nứt Giáp (Split the Plate): `resist_pen_pct` +2.5 · Trọng Kích (Heavy Cleave): `crit_damage_pct` +3.0 · Tàn Khuyết (Shattered Seam): `attack_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Heavy-Plate Halberd Split (Kích Phá Trọng Khải).** Against foes with Sundered, your hits deal +18% more damage and strip 1 buff stack (once per 2 s).
  - Minor: Hook-Blade Rend (Đập Trúng Khe). +12% critical damage.
  - Minor: Tempered Halberd Tip (Rèn Mũi Kích). +8% attack.

### 4. Hộ Thân (Cross-Guard Parry)
- **Small:** `block_rating` +1.5 · `khi_huyet_pct` +1.5
- **Stat notables:** Cán Sắt (Iron-Shod Haft): `block_rating` +3.0 · Vững Thế (Rooted Stance): `khi_huyet_pct` +3.0 · Đỡ Gạt (Cross-Blade Parry): `block_rating` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Halberd Cross-Parry (Hoành Kích Hộ Thân).** When you block an attack, immediately answer with a crescent counter-thrust (`c_trig` 0.45, once per 1.2 s).
  - Minor: Deflect the Edge (Gạt Đao). +10% block rating.
  - Minor: Anchored Heel (Đứng Vững). +6% max health.

### 5. Bất Bại (Vanguard Momentum)
- **Small:** `basic_speed_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Tiến Kích (Advancing Halberd): `basic_speed_pct` +2.5 · Uy Thế (Vanguard Might): `attack_pct` +2.5 · Liên Kích (Unbroken Sweep): `basic_speed_pct` +1.5, `crit_damage_pct` +2.0
- **Effects:**
  - **Major: Overlord Halberd Momentum (Phương Thiên Bá Kích).** Each hit against a Hooked or Sundered foe grants +5% attack for 5 s (stacks up to 4 times).
  - Minor: Swift Haft Turn (Xoay Cán Nhanh). +8% basic speed.
  - Minor: Battlefield Bearing (Khí Thế Sa Trường). Tactical missions yield +10% mission income.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Soul-Hooking Crescent (Nhất Kích Đoạt Hồn)** | keystone | Each time you apply Hooked, deal +30% damage on your next hit and apply Exposed for 3 s (once per 2 s) | Cannot gain evade above 15% | Nguyệt Nha |
| **Sky-Piercing Halberd (Phương Thiên Xuyên Giáp)** | keystone | Even-numbered lunge hits ignore block and gain +30% armor penetration | Basic attack speed cannot exceed +40% | Trực Thứ |
| **Cross-Halberd Dominion (Thập Tự Hoành Thiên)** | keystone | At 4 stacks of Overlord Halberd Momentum, your arts cost 20% less qi and deal +20% more damage | Your ward shields have 20% less capacity | Bất Bại |

## Rivalries & Synergies

- **Rival:** `kich_halberd` (*Sky-Piercing Halberd*) vs `chuong_bell` (*Unbreakable Golden Bell*) — armor-piercing halberd lunge vs resonant bronze barrier.
- **Synergies:** Pairs naturally with Sundered/Exposed exploiters and block-counter frontliners.

## World Trial

- **`ev_dao_trial_kich_halberd`** (`on_discover` at `ruin`, `mountain`, `sect`): A dark-iron crescent halberd planted atop a stone mound on an ancient battlefield. Offers Glimpse (`kich_halberd`), Resonance (+1 tree point), Dao Slip (`kich_halberd`), or a respectful departure.
