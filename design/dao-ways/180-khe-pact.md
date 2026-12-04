# 180 · Khế Ước Đạo · *Song Phương Thiết Khế* (Way of Binding Pacts)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_khe_pact`
> **Road:** Khế Ước Lộ (`defense_pct` +2.0)
> **Theme stats:** `defense_pct`, `accuracy_pct`, `resist_pct`, `status_resist_pct`, `ward_efficiency_pct`, `dao_tam`, `health_regen_pct`, `linh_luc_regen_pct`

## Build directions

1. **Symmetric Law.** Remove evasion variance with high accuracy and `no_evade`, trading your own evade for steady damage dampening.
2. **Breach Retribution.** Punish every enemy art cast with return damage, ward shields, and linh lực burn.
3. **Compliance Ledger.** Sustain a rhythmic 4–5 s cadence of ward shields, healing, and mutual qi tolls.

## Facets

### 1. Bình Đẳng (Symmetric Clause)
- **Small:** `accuracy_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Cân Bằng (Balanced Scale): `accuracy_pct` +2.5 · Bất Thiên Lệch (No Favoritism): `defense_pct` +2.5 · Đồng Quy (Equal Footing): `resist_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Symmetric Law Clause (Bình Đẳng Điều Khoản).** Gain +20% accuracy and +10% block rating; your attacks cannot miss against foes with evade below 25%.
  - Minor: Measured Stroke (Định Chuẩn Khế). +10% accuracy.
  - Minor: Even Guard (Giáp Đồng Đều). +10% defense.

### 2. Bồi Ước (Breach Penalty)
- **Small:** `resist_pct` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Phạt Kẻ Bội (Punish the Breaker): `resist_pct` +2.5 · Ký Kết Vững (Binding Ink): `status_resist_pct` +2.5 · Truy Đòi (Exact the Toll): `accuracy_pct` +1.5, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Breach Penalty (Bội Ước Phản Phạt).** Whenever the foe fires an art, deal 12% return damage and gain a 3% max-health ward shield for 3 s (once per 3 s).
  - Minor: Strict Clause (Điều Khoản Nghiêm). +10% all resistances.
  - Minor: Notary Seal (Ấn Ký Khế). +10% status resistance.

### 3. Thủ Khế (Strict Compliance)
- **Small:** `ward_efficiency_pct` +1.5 · `health_regen_pct` +1.5
- **Stat notables:** Giữ Trọn Lời (Keep the Word): `ward_efficiency_pct` +2.5 · Hồi Phục Đúng Kỳ (Scheduled Renewal): `health_regen_pct` +2.5 · Đúng Nhịp Khế (Cadence of Law): `linh_luc_regen_pct` +2.0
- **Effects:**
  - **Major: Reward of Compliance (Thủ Khế Đắc Lộc).** Every 5 s, if you did not miss a hit since the last pulse, heal 3% max health and restore 3% max linh lực.
  - Minor: Covenant Ward (Hộ Tráo Khế). +10% ward efficiency.
  - Minor: Steady Pulse (Nhịp Điều Hòa). +12% health regeneration.

### 4. Thuế Khóa (Mutual Toll)
- **Small:** `linh_luc_regen_pct` +1.5 · `ward_efficiency_pct` +1.5
- **Stat notables:** Thuế Đều (Equal Tax): `linh_luc_regen_pct` +2.5 · Khấu Trừ (Balanced Ledger): `ward_efficiency_pct` +2.0, `defense_pct` +1.5 · Hoàn Lại (Pact Rebate): `health_regen_pct` +2.0
- **Effects:**
  - **Major: Mutual Qi Toll (Song Phương Nạp Thuế).** Every 4 s, burn 2% of both combatants' linh lực; you immediately refund 3% of your max linh lực.
  - Minor: Steady Flow (Lưu Thông Đều). +12% linh lực regeneration.
  - Minor: Toll Keeper (Thủ Thuế). Reduce art linh lực cost by 8%.

### 5. Công Chứng (Witnessed Seal)
- **Small:** `dao_tam` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Lời Thề Không Đổi (Unbroken Oath): `dao_tam` +2.5 · Bất Xâm Phạm (Inviolable): `status_resist_pct` +2.5 · Tín Nghĩa (Trusted Word): `resist_pct` +1.5, `dao_tam` +1.5
- **Effects:**
  - **Major: Witnessed Covenant (Khế Ước Minh Chứng).** Gain +10% damage dampening and +10% all resistances while you have a ward shield.
  - Minor: Sect Trust (Tín Nhiệm Tông Môn). Gain +10% mission income and sect favor from completed contracts.
  - Minor: Oath-Bound Heart (Tâm Vững Như Khế). +2 Dao Heart.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Immutable Dual Covenant (Song Phương Thiết Khế)** | keystone | Gain +30% accuracy and +15% damage dampening; your hits cannot be evaded by normal evade | You cannot evade enemy attacks (evade set to 0) | Bình Đẳng |
| **Breach-of-Pact Retribution (Bội Ước Thiên Phạt)** | keystone | Whenever the foe fires an art or gains a buff, burn 4% of their linh lực and deal 20% return damage (once per 2 s) | Your own critical strike chance is reduced by 10% | Bồi Ước |
| **Ironclad Compliance Ledger (Thủ Khế Hoàn Nguyên)** | keystone | Every 4 s, gain a 5% max-health ward shield and heal 3% max health | Your basic attack speed is reduced by 12% | Thủ Khế |

## Rivalries & Synergies

- **Rival:** `khe_pact` (*Immutable Dual Covenant*) vs `mac_diet` (*Quiet Obliteration of All Forms*) — binding reciprocal law vs quiet erasure of all forms and terms.
- **Synergies:** Pairs with defensive counter-attrition and high-accuracy builds.

## World Trial

- **`ev_dao_trial_khe_pact`** (`on_discover` at `city`, `sect`, `market`): A twin-pan bronze balance in a stone pavilion holding absolute equilibrium. Offers Glimpse (`khe_pact`), Resonance (+1 tree point), Dao Slip (`khe_pact`), or leaving it untouched.
