# 261 · Ân Oán Đạo · *Hữu Ân Tất Báo* (Way of Debt & Grudge)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_an_oai`
> **Road:** Ân Oán Lộ (`attack_pct` +2.0)
> **Theme stats:** `attack_pct`, `crit_damage_pct`, `healing_pct`, `khi_huyet_pct`, `pierce_pct`, `khi_van`, `defense_pct`, `accuracy_pct`

## Build directions

1. **Grudge Ledger Scaling.** Accumulate Grudge and Blood Debt stacks whenever struck to ramp attack and critical damage.
2. **Retributive Reflection.** Pair damage reflection with counter strikes (`Reckoning Counter`, `Not One Blow Unpaid`) to punish aggressive foes.
3. **Balanced Scales.** Sustain long exchanges by restoring health on hits and converting heals into temporary attack surges.

## Facets

### 1. Ghi Oán (Ledger of Grudges)
- **Small:** `attack_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Sổ Đỏ (Red Ledger): `attack_pct` +2.5 · Khắc Hận (Carved Grudge): `crit_damage_pct` +2.5 · Ghi Nhớ Đòn (Tally the Blow): `attack_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Keep the Tally (Khắc Cốt Ghi Tâm).** Each time you are hit, gain 1 Grudge stack (cap 8); each stack grants +4% attack.
  - Minor: Red Ink (Mực Đỏ). +8% attack.
  - Minor: Bitter Edge (Mũi Hận). +12% critical damage.

### 2. Trả Oán (Repaying the Debt)
- **Small:** `pierce_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Trả Đủ (Pay in Full): `pierce_pct` +2.5 · Nhắm Đúng (Unerring Claim): `accuracy_pct` +2.5 · Đáp Trả (Sharp Reprisal): `pierce_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Settle the Grudge (Hữu Oán Tất Báo).** When hit, reflect 22% of incoming damage and gain +10% pierce for 4 s (once per 2 s).
  - Minor: Sharp Claim (Đòi Nợ). +10% pierce.
  - Minor: Unerring Eye (Nhớ Mặt). +10% accuracy.

### 3. Báo Ân (Returning Grace)
- **Small:** `healing_pct` +1.5 · `khi_van` +1.5
- **Stat notables:** Đáp Ân (Return Kindness): `healing_pct` +2.5 · Duyên Lành (Good Turn): `khi_van` +2.5 · Nghĩa Tình (Warm Debt): `healing_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Grace in the Clash (Hữu Ân Tất Đáp).** Whenever you heal, gain +10% attack for 4 s (once per 4 s).
  - Minor: Warm Return (Đáp Nghĩa). +10% healing.
  - Minor: Goodwill (Thiện Duyên). +12% fortunate encounter chance in mortal ties.

### 4. Cân Bằng (Fair Scales)
- **Small:** `khi_huyet_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Cán Cân (Balanced Beam): `khi_huyet_pct` +2.5 · Chịu Đòn (Take the Measure): `defense_pct` +2.5 · Công Bình (Even Hand): `defense_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Balanced Scales (Thiên Bình Ân Oán).** Whenever you land a hit, restore 1.5% max health (once per 2.5 s).
  - Minor: Even Ledger (Sổ Phẳng). +10% max health.
  - Minor: Even-Scaled Breath (Giữ Nhịp). +8% damage dampening.

### 5. Thanh Toán (Final Reckoning)
- **Small:** `crit_damage_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Tính Sổ (Close the Book): `crit_damage_pct` +2.5 · Đòn Quyết (Final Claim): `attack_pct` +2.5 · Sòng Phẳng (Square the Debt): `crit_damage_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Reckoning Counter (Thanh Toán Sòng Phẳng).** When hit while below 70% health, unleash a counter strike (`c_trig` 0.45, once per 3 s).
  - Minor: Heavy Interest (Lãi Nặng). +15% critical damage.
  - Minor: Final Entry (Chốt Sổ). +8% armor penetration.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Blood Debt Paid Tenfold (Huyết Trái Thập Bội)** | keystone | Gain 1 Grudge stack whenever hit (cap 10); at 5+ stacks, your hits deal +25% damage and +20% critical damage | Reduces evade by 12% | Ghi Oán |
| **Not One Blow Unpaid (Nhất Kích Tất Hoàn)** | keystone | Whenever you are hit, reflect 35% of incoming damage and unleash a counter strike (`c_trig` 0.40, once per 1.8 s) | Reduces max linh lực by 12% | Trả Oán |
| **Grace and Grudge Balanced (Ân Oán Phân Minh)** | keystone | Whenever you hit a foe, restore 1.5% max health (once per 2 s); whenever you are hit, gain +12% damage dampening for 3 s (once per 4 s) | Reduces basic speed by 10% | Báo Ân |

## Rivalries & Synergies

- **Rival:** `an_oai` (*Blood Debt Paid Tenfold*) vs `tu_tinh` (*Never Miss Twice*) and `tu_do` (*No Chain Can Hold the Wind*).
- **Synergies:** Pairs well with bruiser, lifesteal, and thorn-reflection Ways that thrive on trading hits.

## World Trial

- **`ev_dao_trial_an_oai`** (`on_arrive` at `market`, `crossroads`, `tavern`): A wooden plaque reading 'Every Debt Repaid' above brass scales in exact equilibrium. Offers Glimpse (`an_oai`), Resonance (+1 tree point), Dao Slip (`an_oai`), or a quiet departure.
