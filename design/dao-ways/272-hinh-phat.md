# 272 · Hình Phạt Đạo · *Thiên Luật Trừng Giới* (Way of Heavenly Punishment)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_hinh_phat`
> **Road:** Thiên Hình Lộ (`defense_pct` +2.0)
> **Theme stats:** `defense_pct`, `resist_pct`, `attack_pct`, `accuracy_pct`, `dao_tam`, `block_rating`, `timer_resist_pct`, `soul_res_pct`

## Build directions

1. **Guilt Accumulation.** Punish enemy crits and art casts by building Guilt stacks into free judgment strikes and Paralytic windows.
2. **Backlash Retribution.** Combine block-return damage with art-cast backlash to wear down burst-heavy opponents.
3. **Sanctioned Recovery.** Inflict Withering and Pressed on casters so sustained fights tip steadily in your favor.

## Facets

### 1. Xét Xử (Indictment)
- **Small:** `accuracy_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Lập Án (Write the Charge): `accuracy_pct` +2.5 · Công Chính (Impartial Edge): `attack_pct` +2.0 · Minh Sát (Clear Judgment): `dao_tam` +2.0
- **Effects:**
  - **Major: Heavenly Indictment (Thiên Luật Định Tội).** When the foe gains a buff or lands a crit, add 1 Guilt stack (cap 6); each stack grants you +5% attack and +4% defense.
  - Minor: All-Seeing Law (Mắt Trời Không Lọt). +12% accuracy.
  - Minor: Righteous Bearing (Chính Khí). +8% defense.

### 2. Phạt Dư (Punish Excess)
- **Small:** `resist_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Cấm Vượt Mức (Forbid Excess): `resist_pct` +2.5 · Trọng Giới (Heavy Sanction): `defense_pct` +2.5 · Định Tội (Seal the Verdict): `accuracy_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Backlash of Excess (Phạt Pháp Phản Chấn).** When the foe fires an art, return 18% of your attack as punishing backlash damage (once per 1.5 s) and apply 1 Pressed stack.
  - Minor: Trim the Surplus (Cắt Bớt Dư Thừa). +10% all resistances.
  - Minor: Curb Excess (Khắc Chế Tà Khí). +10% soul resistance.

### 3. Cấm Trị (Sanction Recovery)
- **Small:** `attack_pct` +1.5 · `timer_resist_pct` +1.5
- **Stat notables:** Án Phạt Huyết Mạch (Sanction the Pulse): `attack_pct` +2.5 · Bất Dung Hồi Phục (Deny Recovery): `timer_resist_pct` +2.5 · Nghiêm Hình (Stern Decree): `defense_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Punish the Mending (Thiên Phạt Đoạt Hồi).** When the foe restores health, strike them for a free backlash hit (`c_trig` 0.35, once per 1.5 s) and inflict 1 Withering stack for 4 s.
  - Minor: Unforgiven (Trọng Tội Khó Tha). Your hits apply 1 Sundered stack for 3 s (once per 2 s).
  - Minor: Law Over Time (Kháng Thời Hạn). +10% timer resistance.

### 4. Trừng Giới (Retribution)
- **Small:** `block_rating` +1.5 · `defense_pct` +1.5
- **Stat notables:** Đỡ Tội (Brace the Scale): `block_rating` +2.5 · Thân Như Thiết Luật (Iron-Law Body): `defense_pct` +2.5 · Phản Phạt (Retributive Guard): `block_rating` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Iron-Law Retribution (Thiết Luật Phản Phạt).** When you block an attack, return 25% of incoming damage and add 1 Guilt stack (once per 1 s).
  - Minor: Shield of Equity (Thuẫn Công Chính). +10% block rating.
  - Minor: Unbending Will (Tâm Bất Khuất). +12% heart demon resistance.

### 5. Thiên Uy (Heavenly Majesty)
- **Small:** `dao_tam` +2.0 · `soul_res_pct` +1.5
- **Stat notables:** Đạo Tâm Như Sắt (Iron Dao Heart): `dao_tam` +2.5 · Uy Nghiêm Chấn Nhiếp (Awe-Inspiring Decree): `soul_res_pct` +2.5 · Thiên Phán (Heavenly Verdict): `attack_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Heavenly Verdict (Thiên Uy Giáng Phạt).** At 6 Guilt stacks, consume them to deal a free judgment strike (`c_trig` 0.55) and apply 1 Paralytic stack for 2 s.
  - Minor: Sect Authority (Uy Tín Tông Môn). +10% mission income.
  - Minor: Righteous Soul-Guard (Hộ Hồn Chính Khí). +10% soul resistance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Absolute Backlash Decree (Thiên Hình Phản Chấn)** | keystone | Whenever the foe fires an art or lands a crit, immediately fire a free counter-hit (`c_trig` 0.40, once per 1.2 s) | Your art speed is reduced by 15% | Phạt Dư |
| **Sanction of Zero Recovery (Hình Luật Tuyệt Hồi)** | keystone | Foes with 2+ debuffs take +20% more damage from your judgment hits and cannot trigger healing surges freely | Your own healing effectiveness is reduced by 20% | Cấm Trị |
| **Nine-Heaven Execution Tripod (Cửu Thiên Hình Đỉnh)** | keystone | Guilt stacks cap at 10; every 5 stacks trigger a free judgment strike without consuming stacks (once per 2 s) | Your evade is reduced by 15% | Thiên Uy |

## Rivalries & Synergies

- **Rival:** `hinh_phat` (*Absolute Backlash Decree*) vs `tuyet_doi` (*Inviolable Decree*) — reactive judicial punishment vs unconditional offensive decree.
- **Synergies:** Works cleanly with block-heavy defense Ways or debuff-stacking rules.

## World Trial

- **`ev_dao_trial_hinh_phat`** (`on_discover` at `ruin`, `sect`, `mountain`): A three-legged bronze tripod engraved with old decrees in a ruined hall. Offers Glimpse (`hinh_phat`), Resonance (+1 tree point), Dao Slip (`hinh_phat`), or a respectful departure.
