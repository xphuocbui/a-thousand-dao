# 274 · Chế Hành Đạo · *Dĩ Chế Ngự Động* (Way of Restraint & Checks)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_thue_cost`
> **Road:** Chế Hành Lộ (`linh_luc_pct` +2.0)
> **Theme stats:** `linh_luc_pct`, `linh_luc_regen_pct`, `art_cost_pct`, `defense_pct`, `resist_pct`, `than_thuc_cost_pct`, `block_rating`, `timer_resist_pct`

## Build directions

1. **Cast Levy Attrition.** Tax every enemy art with linh lực burn and `qi_disruption`, turning their own offense into depletion.
2. **Tax-Fed Sustain.** Reclaim drained enemy qi to fuel your own art rotation and maintain higher linh lực share.
3. **Dry-Well Dominance.** Once the foe drops below 40–50% linh lực, unlock damage amplification, damage reduction, and periodic `sealed_qi`.

## Facets

### 1. Tăng Thuế (Cast Tax)
- **Small:** `linh_luc_pct` +1.5 · `defense_pct` +1.0
- **Stat notables:** Thuế Pháp Quyết (Art Levy): `linh_luc_pct` +2.5 · Trọng Lệ (Heavy Tariff): `defense_pct` +2.0 · Tiết Kiệm Linh Lực (Frugal Flow): `art_cost_pct` +2.5
- **Effects:**
  - **Major: Heavy Cast Levy (Pháp Thuế Nặng Nề).** Whenever the foe fires an art, burn 4% of their max linh lực and apply 1 Qi Disruption stack for 3 s (once per 1.5 s).
  - Minor: Lean Expenditure (Giảm Hao Tổn). +8% art cost reduction.
  - Minor: Qi Quota (Định Mức Linh Lực). +10% max linh lực.

### 2. Triệt Mạch (Drain the Source)
- **Small:** `linh_luc_regen_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Hút Cạn Suối Nguồn (Dry the Spring): `resist_pct` +2.5 · Bù Đắp Chân Nguyên (Replenish True Qi): `linh_luc_regen_pct` +2.5 · Kiềm Chế Linh Đạo (Curb Spirit Flow): `than_thuc_cost_pct` +2.0
- **Effects:**
  - **Major: Tax-Fed Restoration (Thuế Chuyển Bồi Nguyên).** When the foe pays extra cost or has qi drained, restore 3% of your max linh lực (once per 1.2 s).
  - Minor: Deep Qi Sea (Khí Hải Sâu Rộng). +10% linh lực regeneration.
  - Minor: Press the Vein (Đè Nén Linh Mạch). Your hits apply 1 Heavy Breath stack for 3 s (once per 2 s).

### 3. Phản Thu (Cost Backlash)
- **Small:** `block_rating` +1.5 · `defense_pct` +1.5
- **Stat notables:** Ngăn Dòng Pháp Thuật (Dam the Spell): `block_rating` +2.5 · Cân Bằng Lực Lượng (Balance of Force): `defense_pct` +2.5 · Kháng Cự Hao Tổn (Resist the Toll): `timer_resist_pct` +2.0
- **Effects:**
  - **Major: Exhaustion Backlash (Kiệt Lực Phản Chấn).** When the foe's linh lực is drained or taxed, deal a free backlash strike (`c_trig` 0.30, once per 1.8 s).
  - Minor: Taxing Guard (Chắn Đòn Hao Khí). +10% block rating.
  - Minor: Exact Ledger (Tính Toán Chuẩn Xác). +8% trading and mission income.

### 4. Áp Chế (Suppressive Check)
- **Small:** `resist_pct` +1.5 · `timer_resist_pct` +1.5
- **Stat notables:** Khóa Nhịp Xuất Chiêu (Check the Tempo): `timer_resist_pct` +2.5 · Giữ Thế Cân Bằng (Hold the Balance): `resist_pct` +2.5 · Tiết Chế Thần Thức (Temper Spirit Sense): `than_thuc_cost_pct` +2.0
- **Effects:**
  - **Major: Check-and-Bind (Chế Hành Tỏa Khí).** While the foe is below 50% linh lực, you take 15% less damage and deal +15% more damage.
  - Minor: Steady Scale (Vững Như Bàn Cân). +10% all resistances.
  - Minor: Control the Pace (Kiểm Soát Tiết Tấu). +10% timer resistance.

### 5. Tiết Lưu (Throttled Flow)
- **Small:** `art_cost_pct` +1.5 · `linh_luc_pct` +1.5
- **Stat notables:** Tiết Lưu Chân Khí (Throttle the Current): `art_cost_pct` +2.5 · Trữ Khí Lâu Dài (Long Reserve): `linh_luc_pct` +2.5 · Hồi Khí Nhanh (Swift Recovery): `linh_luc_regen_pct` +2.0
- **Effects:**
  - **Major: Tribute of Ten Thousand Arts (Vạn Pháp Triều Cống).** Every 2nd foe art fired grants you +12% art speed and +10% defense for 4 s (stacks up to 3 times).
  - Minor: Measured Stream (Dòng Chảy Điều Độ). +10% art cost reduction.
  - Minor: Qi Reservoir (Kho Dự Trữ). +12% max linh lực.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Inescapable Heavenly Levy (Thiên Thuế Vô Miễn)** | keystone | Every foe art burns 8% of their max linh lực and deals 12% of their attack back to them as backlash damage | Your own art costs are increased by 15% | Tăng Thuế |
| **Law of the Dry Well (Khô Kiệt Chi Luật)** | keystone | While the foe is below 40% linh lực, your hits deal +25% more damage and apply 1 Sealed Qi stack every 5 s | Your crit chance is reduced by 10% | Triệt Mạch |
| **Absolute Equilibrium Check (Chế Hành Tuyệt Đối)** | keystone | You gain +20% damage reduction and +20% linh lực regeneration whenever your linh lực share exceeds the foe's | Your basic attack speed is reduced by 12% | Tiết Lưu |

## Rivalries & Synergies

- **Rival:** `thue_cost` (*Inescapable Heavenly Levy*) vs `tuoc_doat` (*Devour the Qi Sea*) — taxing casts through systemic balance vs predatory qi theft.
- **Synergies:** Synergizes strongly with `phong_an` to keep depleted foes locked out of recovery.

## World Trial

- **`ev_dao_trial_thue_cost`** (`on_arrive` at `town`, `sect`, `ruin`): A black-iron balance scale beside an old stone gate that weighs every ounce of qi expenditure. Offers Glimpse (`thue_cost`), Resonance (+1 tree point), Dao Slip (`thue_cost`), or a quiet bypass.
