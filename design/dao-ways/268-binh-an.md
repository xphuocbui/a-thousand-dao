# 268 · Bình Đạm Đạo · *Bình Đạm Thủ Nhất* (Way of Plain Serenity)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_binh_an`
> **Road:** Bình Đạm Lộ (`defense_pct` +2.0)
> **Theme stats:** `defense_pct`, `resist_pct`, `accuracy_pct`, `attack_pct`, `block_rating`, `dao_tam`, `health_regen_pct`, `soul_res_pct`

## Build directions

1. **Crit-Dampening Bastion.** Suppress enemy crit spikes with *Heart Like Still Water*, *Ordinary Mind Is the Way*, and *Ten Thousand Waves Stir Not*.
2. **Zero-Crit Consistency.** Commit to *No Tricks, Only Truth* to trade away crits for +24% non-crit damage and high accuracy.
3. **Measured Block & Guard.** Stack `block_rating`, `defense_pct`, and `resist_pct` for steady heals on blocks and pulse-based attack/defense scaling.

## Facets

### 1. Tĩnh Lặng (Still Water)
- **Small:** `defense_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Mặt Hồ Phẳng (Flat Lake): `defense_pct` +2.5 · Không Gợn Sóng (Rippleless): `resist_pct` +2.5 · Lòng Tĩnh (Calm Depth): `defense_pct` +1.5, `dao_tam` +1.5
- **Effects:**
  - **Major: Heart Like Still Water (Tâm Như Chỉ Thủy).** Enemy crits against you deal 25% less damage, and you gain +10% defense.
  - Minor: Keep Pace (Giữ Nhịp). +8% defense.
  - Minor: Unrippled Breath (Lặng Tiếng). +8% elemental resistance.

### 2. Quân Bình (Even Measure)
- **Small:** `attack_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Đánh Đều Tay (Even Hand): `attack_pct` +2.5 · Không Lệch (Unerring Line): `accuracy_pct` +2.5 · Vững Thế (Square Stance): `attack_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: True Plain Skill (Bình Đạm Chân Công).** Gain +14% attack and +14% accuracy, trading flashy bursts for reliable strikes.
  - Minor: Standard Stroke (Đòn Chuẩn). +8% attack.
  - Minor: Level Eye (Mắt Bình Thường). +10% accuracy.

### 3. Thủ Nhất (Holding the One)
- **Small:** `block_rating` +2.0 · `resist_pct` +1.5
- **Stat notables:** Giữ Một Mối (Hold One Thread): `block_rating` +2.5 · Chịu Đòn Đều (Steady Guard): `resist_pct` +2.5 · Vững Tâm (Firm Center): `block_rating` +1.5, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Guard the One (Thủ Nhất Bất Loạn).** When you block an attack, reduce incoming damage by an additional 10% and restore 2% max health (once per 2 s).
  - Minor: Steady Arm (Cánh Tay Vững). +12 block rating.
  - Minor: Unflustered (Không Hoảng). +10% soul resistance.

### 4. Đạm Bạc (Frugal Clarity)
- **Small:** `health_regen_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Cơm Thanh Đạm (Simple Meal): `health_regen_pct` +2.5 · Ít Dục (Few Desires): `dao_tam` +2.5 · Sống Giản Dị (Plain Living): `health_regen_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Frugality Clarifies Purpose (Đạm Bạc Minh Chí).** Every 5 s pulse, gain +4% attack and +4% defense (stacks up to 4 times) as long as your health stays above 40%.
  - Minor: Clean Cloth (Áo Vải Sạch). +10% health regeneration.
  - Minor: Quiet Upkeep (Sống Thanh Bạch). Reduces daily sect and formation upkeep costs by 10%.

### 5. Thường Hằng (Everyday Constancy)
- **Small:** `accuracy_pct` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Ngày Qua Ngày (Day by Day): `attack_pct` +2.0, `accuracy_pct` +1.0 · Bền Lòng (Even Spirit): `soul_res_pct` +2.5 · Không Chấp (Unattached): `resist_pct` +1.5, `dao_tam` +1.5
- **Effects:**
  - **Major: Ordinary Mind Is the Way (Bình Thường Tâm Thị Đạo).** When the enemy lands a crit on you, dampen their next 2 hits by 15% damage (once per 4 s).
  - Minor: Regular Breath (Thở Đều Đặn). +8% elemental resistance.
  - Minor: Daily Drill (Tập Luyện Đều). +4% steady cultivation speed.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ten Thousand Waves Stir Not (Vạn Ba Bất Kinh)** | keystone | Cap enemy crit damage against you and gain +18% damage reduction against crits, plus +15% defense | Your own crit chance is reduced by 20% | Tĩnh Lặng |
| **No Tricks, Only Truth (Vô Kỳ Vô Quái)** | keystone | Your non-crit hits deal +24% more damage and never miss against enemies below +30% evade | Your crits deal no bonus crit damage (crit multiplier capped) | Quân Bình |
| **Enduring Plainness (Bình Đạm Trường Cửu)** | keystone | Gain +15% block rating, +15% elemental resistance, and +15% attack | Your art speed and basic speed cannot exceed +15% | Thủ Nhất |

## Rivalries & Synergies

- **Rival:** `binh_an` (*Ten Thousand Waves Stir Not*) vs `khat_vong` (*Victory or Ruin*) — calm crit-dampening consistency vs desperate low-health crit fury.
- **Rival:** `tuy_nguyen` (*Heaven and Earth Follow Affinity*) vs `binh_an` (*Enduring Plainness*) — opportunistic fortune-riding vs rigid unchanging routine.
- **Synergies:** Strong counter to crit-burst assassins and glass-cannon builds.

## World Trial

- **`ev_dao_trial_binh_an`** (`on_fight_end` at `sect`, `town`, `pavilion`): A small mirror-still lake beneath willows that raises not a single ripple after battle. Offers Glimpse (`binh_an`), Resonance (+1 tree point), Dao Slip (`binh_an`), or a slow walk along the bank.
