# 218 · Ám Khí Đạo · *Cơ Quan Ẩn Sát* (Way of Hidden Mechanisms)

> **Category:** `arms` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_am_khi`
> **Road:** Cơ Quan Lộ (`crit_chance_pct` +2.0)
> **Theme stats:** `crit_chance_pct`, `accuracy_pct`, `pierce_pct`, `evade_pct`, `stealth`, `basic_speed_pct`, `art_speed_pct`, `attack_pct`

## Build directions

1. **Feint-and-Trigger.** Turn blocked or evaded attacks into block-ignoring concealed spring-hits via *Feint-and-Concealed Strike*.
2. **Spring-Loaded Burst.** Trigger bonus micro-hits every 3rd or 4th strike with *Cocked-Spring Hidden Bolt* and *Hundred-Mechanism Box* while stacking Exposed.
3. **Blind-Spot Execution.** Exploit Exposed and Off-Guard targets with *Guard-Slipping Concealed Blade* and *Shadowless Mechanism Kill*.

## Facets

### 1. Hư Chiêu (Feint Opening)
- **Small:** `accuracy_pct` +1.5 · `crit_chance_pct` +1.0
- **Stat notables:** Đánh Lạc Hướng (Misdirecting Strike): `accuracy_pct` +2.5 · Lộ Sơ Hở (Find the Opening): `crit_chance_pct` +2.0 · Giả Công (Feinted Thrust): `basic_speed_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Feint-and-Concealed Strike (Hư Thực Tương Sinh).** When your attack is blocked or evaded, trigger a concealed spring-hit (`c_trig` 0.42, once per 1.2 s) that bypasses block.
  - Minor: Sleeve Cover (Che Tay Áo). +10% stealth.
  - Minor: Eye the Seam (Nhìn Khe Giáp). +10% accuracy.

### 2. Cơ Quan (Spring Trigger)
- **Small:** `basic_speed_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Lò Xo Ngầm (Hidden Spring): `basic_speed_pct` +2.5 · Mũi Tên Ngắn (Short Bolt): `pierce_pct` +2.5 · Bấm Nút (Hair-Trigger): `art_speed_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Cocked-Spring Hidden Bolt (Tụ Cơ Ám Tiễn).** Every 3rd hit you land releases a concealed bolt (`c_trig` 0.40) that applies 1 Exposed stack for 3 s.
  - Minor: Sensitive Latch (Chốt Nhạy). +8% basic speed.
  - Minor: Concealed Edge (Mũi Ngầm Sắc). +8% pierce.

### 3. Tử Huyệt (Blind-Spot Crit)
- **Small:** `crit_chance_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Đâm Lén (Blind-Spot Strike): `crit_chance_pct` +2.0 · Xuyên Khe (Slip the Guard): `pierce_pct` +2.5 · Bất Ngờ (Sudden Snap): `attack_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Guard-Slipping Concealed Blade (Ẩn Nhận Xuyên Hộ).** Against foes with Exposed or Off-Guard, your hits gain +25% ward bypass and +15% critical chance.
  - Minor: Surprise Snap (Đòn Bất Ngờ). +6% critical chance.
  - Minor: Hidden Angle (Khe Ám Sát). +10% armor penetration.

### 4. Phản Hoàn (Trap Counter)
- **Small:** `evade_pct` +1.5 · `stealth` +1.0
- **Stat notables:** Lách Bóng (Shadow Slip): `evade_pct` +2.5 · Ẩn Khí (Veiled Aura): `stealth` +2.5 · Cạm Bẫy (Tripwire Snap): `evade_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Trip-Mechanism Counter (Đạp Cơ Phản Kích).** When you evade an attack, apply 1 Off-Guard stack to the attacker and fire a concealed dart (`c_trig` 0.35, once per 1.2 s).
  - Minor: Blurred Silhouette (Thân Ảnh Mờ). +6% evade.
  - Minor: Fine Mechanism (Chế Tạo Tinh Xảo). +8% refining success.

### 5. Thiên Cơ (Multi-Mechanism)
- **Small:** `art_speed_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Chuyển Khớp (Swift Switch): `art_speed_pct` +2.5 · Ngầm Độc Lực (Hidden Force): `attack_pct` +2.5 · Liên Khớp (Linked Gears): `art_speed_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Chain-Trigger Concealed Volley (Liên Hoàn Ám Khí).** When you fire an art, trigger 1 concealed mechanism hit (`c_trig` 0.38) and gain +10% critical chance for 3 s.
  - Minor: Quick Reload (Thay Đạn Nhanh). +8% art speed.
  - Minor: Spring Tension (Lực Lò Xo). +8% attack.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Feint Concealing Death (Hư Chiêu Tàng Sát)** | keystone | Every concealed free hit deals +30% more damage and applies 1 Sundered stack for 4 s | Your direct basic hit damage is reduced by 10% | Hư Chiêu |
| **Shadowless Mechanism Kill (Vô Ảnh Đoạt Mệnh)** | keystone | Your critical hits ignore block and bypass 30% of the foe's ward | Your max health is reduced by 12% | Tử Huyệt |
| **Hundred-Mechanism Box (Bách Bảo Hạp)** | keystone | Every 4th hit triggers two sequential concealed micro-hits (`c_trig` 0.30 each, once per 2 s) | Cannot gain defense above +15% | Thiên Cơ |

## Rivalries & Synergies

- **Rival:** `am_khi` (*Feint Concealing Death*) vs `cuoc_kick` (*Single Kick Breaks Stance*) — concealed trap-work vs open whirlwind momentum.
- **Synergies:** Pairs with crit-rate scaling, hit-count procs, and Exposed/Sundered debuffers.

## World Trial

- **`ev_dao_trial_am_khi`** (`on_secret_realm` at `ruin`, `cave`, `sect`): An intricate brass mechanism box rigged with hair-trigger springs in a sealed chamber. Offers Glimpse (`am_khi`), Resonance (+1 tree point), Dao Slip (`am_khi`), or leaving the trap untouched.
