# 147 · Sử Đạo · *Sử Bút Ghi Công Tội* (Way of the Living Chronicle)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_su_chron`
> **Road:** Sử Bút Lộ (`accuracy_pct` +2.0)
> **Theme stats:** `attack_pct`, `defense_pct`, `accuracy_pct`, `ngo_tinh`, `dao_tam`, `resist_pct`, `crit_damage_pct`, `khi_huyet_pct`

## Build directions

1. **Annal Accumulation.** Record every hit dealt and taken into Annal stacks (up to 12) to scale both attack and defense steadily.
2. **Weighted Verdict.** Spend accumulated Annal stacks at 10+ for a +38% damage judgment art that inflicts 2 Sundered stacks.
3. **Mirror of Antiquity.** Absorb enemy arts to stack all resistances up to +24% and sustain linh lực through unbroken lineage.

## Facets

### 1. Ghi Chép (Recording Brush)
- **Small:** `accuracy_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Chép Thực (True Record): `accuracy_pct` +2.5 · Bút Lực (Brush Force): `attack_pct` +2.5 · Ký Sự (Annal Entry): `attack_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Chronicle of Deeds (Nhật Ký Chiến Công).** Gain 1 Annal stack whenever you land a hit or take a hit (cap 10); each stack grants +1.5% attack.
  - Minor: Deep Ink (Mực Đậm). +10% accuracy.
  - Minor: Retained Memory (Ghi Nhớ). +8% attack.

### 2. Phán Quyết (Weighted Judgment)
- **Small:** `crit_damage_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Định Tội (Pass Judgment): `crit_damage_pct` +2.5 · Trọng Bút (Heavy Verdict): `attack_pct` +2.5 · Chí Công (Impartial Weight): `crit_damage_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Chronicle Verdict (Sử Bút Định Án).** At 8+ Annal stacks, your next art deals +26% damage and applies 1 Sundered stack for 4 s (once per 4 s).
  - Minor: Weigh Merit and Fault (Cân Công Tội). +12% critical damage.
  - Minor: Sharp Verdict (Án Văn Sắc). Your arts gain +10% armor penetration against Sundered foes.

### 3. Giám Cổ (Mirror of Antiquity)
- **Small:** `defense_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Tiền Sự (Past Lessons): `defense_pct` +2.5 · Bất Dịch (Unchanged Principle): `resist_pct` +2.5 · Thủ Thành (Hold the Annals): `khi_huyet_pct` +2.0, `defense_pct` +1.5
- **Effects:**
  - **Major: Learn From Every Blow (Ôn Cố Tri Tân).** Each time you are hit, gain +3% defense and +3% all resistances for 5 s (stacks up to 4 times).
  - Minor: Bamboo-Slip Armor (Giáp Thẻ Tre). +10% defense.
  - Minor: Endure and Record (Chịu Đòn Ghi Nhớ). +8% all resistances.

### 4. Truyền Thừa (Living Lineage)
- **Small:** `ngo_tinh` +1.5 · `dao_tam` +1.5
- **Stat notables:** Bác Học (Broad Learning): `ngo_tinh` +2.5 · Chí Thành (Steadfast Integrity): `dao_tam` +2.5 · Nối Dòng (Carry the Lineage): `ngo_tinh` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Unbroken Lineage (Văn Mạch Bất Tuyệt).** Gain +15% status resistance and restore 2% max linh lực whenever you fire an art at 5+ Annal stacks.
  - Minor: Read the Annals (Đọc Sử Minh Trí). +10% max health.
  - Minor: Compile Field Notes (Biên Soạn Dã Sử). Recording ruins and lore grants +10% mission income.

### 5. Thiết Bút (Iron Brush)
- **Small:** `accuracy_pct` +1.5 · `khi_huyet_pct` +1.5
- **Stat notables:** Bút Thép (Steel Nib): `accuracy_pct` +2.5 · Thẳng Thắn (Unbending Spine): `khi_huyet_pct` +2.5 · Khắc Đá (Carved in Stone): `defense_pct` +2.0, `attack_pct` +1.5
- **Effects:**
  - **Major: Unflinching Iron Brush (Trực Bút Bất Khuất).** Your arts ignore 15% of enemy block and deal +12% damage while above 60% health.
  - Minor: Rigid Tip (Mũi Bút Cứng). +10% armor penetration.
  - Minor: Mountain-Steady Heart (Tâm Vững Như Sơn). +12% timer resistance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Iron Brush of the Annals (Xuân Thu Thiết Bút)** | keystone | Gain 1 Annal stack whenever you land a hit or take a hit (cap 12); each stack grants +1.5% attack and +1.5% defense | Evade is reduced by 12% | Ghi Chép |
| **Clear Judgment of Merit and Fault (Công Tội Phân Minh)** | keystone | At 10+ Annal stacks, your next art consumes 8 stacks to deal +38% damage and apply 2 Sundered stacks for 4 s | Basic attack speed is reduced by 12% | Phán Quyết |
| **History as a Mirror (Dĩ Sử Vi Giám)** | keystone | Each time you are hit by a foe art, gain +8% all resistances for 5 s (stacks up to 3 times) | Critical chance is reduced by 8% | Giám Cổ |

## Rivalries & Synergies

- **Rival:** `chiem_omen` (*Six-Line Auspicious Omen*) and `ba_hi` (*Hundred-Faced Stage Mask*) vs `su_chron` (*Iron Brush of the Annals*) — recorded historical weight vs fickle omens and painted masks.
- **Synergies:** Pairs well with bruiser art builds that trade blows and reward sustained exchanges.

## World Trial

- **`ev_dao_trial_su_chron`** (`on_fight_end` at `ruin`, `sect`, `city`): A bronze-bound bundle of bamboo slips recording every strike and parry of an ancient duel. Offers Glimpse (`su_chron`), Resonance (+1 tree point), Dao Slip (`su_chron`), or a quiet departure.
