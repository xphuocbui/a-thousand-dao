# 167 · Cần Cù Đạo · *Cần Năng Bổ Chuyết* (Way of Relentless Diligence)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_can_cu`
> **Road:** Cần Hành Lộ (`basic_speed_pct` +2.0)
> **Theme stats:** `basic_speed_pct`, `attack_pct`, `mission_income_pct`, `cultivation_speed_pct`, `health_regen_pct`, `linh_luc_regen_pct`, `accuracy_pct`, `dao_tam`

## Build directions

1. **Steady Diligence Stacking.** Land consistent basic hits without missing to build Diligence and Step stacks, turning raw persistence into compounding basic speed and damage.
2. **Honest Discipline & Recovery.** Pair high accuracy, status resist, and pulse-based linh lực recovery so prolonged engagements never run dry.
3. **Labor's Harvest.** Leverage mission income bonuses alongside reliable basic-hit pressure for steady progression both inside and outside combat.

## Facets

### 1. Tích Bước (Step by Step)
- **Small:** `basic_speed_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Cần Bộ (Steady Stride): `basic_speed_pct` +2.5 · Luyện Quyền (Daily Drill): `attack_pct` +2.5 · Bất Đãi (Unflagging Pace): `basic_speed_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Small Steps Make Greatness (Tích Tiểu Thành Đại).** Every 5 basic hits you land grant +5% attack and +4% basic speed (stacks up to 5 times).
  - Minor: One Step Daily (Mỗi Ngày Một Bước). +8% basic speed.
  - Minor: Steady Rhythm (Đều Đặn Không Ngừng). +6% attack.

### 2. Cần Lao (Tireless Labor)
- **Small:** `mission_income_pct` +1.5 · `health_regen_pct` +1.5
- **Stat notables:** Cần Lao Sinh Tài (Labor Yields Harvest): `mission_income_pct` +2.5 · Bền Sức (Enduring Stamina): `health_regen_pct` +2.5 · Thủ Nghiệp (Honest Craft): `mission_income_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Unbroken Effort (Bất Khả Gián Đoạn).** Each hit landed grants 1 Diligence stack (+3% damage dealt, cap 5); missing resets 2 stacks.
  - Minor: Diligent Errands (Chăm Chỉ Nhận Việc). +15% mission income.
  - Minor: Untiring Frame (Không Ngại Nhọc). +8% health regen.

### 3. Thủ Khảo (Honest Discipline)
- **Small:** `accuracy_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Chính Chuẩn (True Aim): `accuracy_pct` +2.5 · Định Tâm (Steadfast Heart): `dao_tam` +2.5 · Không Lệch (Unwavering Hand): `accuracy_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Disciplined Resolve (Chính Tâm Định Lực).** While above 50% HP, gain +12% accuracy and +10% status resist.
  - Minor: Measured Strike (Nhắm Chắc). +10% accuracy.
  - Minor: Keep the Rule (Giữ Kỷ Luật). +12% timer resist.

### 4. Nhật Nhật (Day After Day)
- **Small:** `linh_luc_regen_pct` +1.5 · `accuracy_pct` +1.0
- **Stat notables:** Tảo Tu (Morning Practice): `linh_luc_regen_pct` +2.5 · Hành Trì (Daily Cultivation): `cultivation_speed_pct` +1.5, `dao_tam` +1.5 · Tức Khí (Measured Breath): `linh_luc_regen_pct` +1.5, `health_regen_pct` +1.5
- **Effects:**
  - **Major: Drip Pierces Stone (Tích Thủy Xuyên Thạch).** Every 3 pulses restore 2.5% max linh lực and gain +6% basic speed for 3 s.
  - Minor: Even Breathing (Hơi Thở Đều). +10% linh lực regen.
  - Minor: Nightly Reflection (Dưỡng Thần Mỗi Đêm). +8% health regen increase.

### 5. Bền Bỉ (Unyielding Persistence)
- **Small:** `attack_pct` +1.5 · `health_regen_pct` +1.0
- **Stat notables:** Chịu Đựng (Quiet Endurance): `health_regen_pct` +2.5 · Đánh Lại (Press Again): `attack_pct` +2.0, `accuracy_pct` +1.0 · Bất Khuất (Unbent Will): `dao_tam` +2.0, `basic_speed_pct` +1.0
- **Effects:**
  - **Major: Heaven Rewards Diligence (Thiên Đạo Thù Cần).** When your attack is blocked or evaded, gain +15% accuracy and +8% pierce on your next hit.
  - Minor: Never Discouraged (Không Nản Lòng). When evaded, restore 2% max linh lực (once per 2 s).
  - Minor: Grind Iron to Needle (Mài Sắt Thành Kim). +8% basic attack power.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Diligence Outlasts Genius (Cần Năng Bổ Chuyết)** | keystone | Basic hits gain +4% more damage per Diligence stack (cap 8 stacks) | Your art speed is reduced by 15% | Tích Bước |
| **Water Pierces Stone (Thủy Tích Thạch Xuyên)** | keystone | Every 10th hit you land ignores block and deals +40% more damage | Your critical chance is capped at 0% (cannot crit) | Nhật Nhật |
| **Honest Labor's Harvest (Thiên Thù Cần Lao)** | keystone | Gain +25% mission income and +12% basic speed in combat | You cannot gain linh lực on hit | Bền Bỉ |

## Rivalries & Synergies

- **Rival:** `can_cu` (*Water Pierces Stone*) vs `phu_du` (*Burn the Candle at Both Ends*) — patient non-crit accumulation versus reckless opening-second critical burst.
- **Synergies:** Pairs naturally with `thuan_phac` for basic-attack mastery or `tang_thuong` for long-duration endurance fights.

## World Trial

- **`ev_dao_trial_can_cu`** (`on_arrive` at `village`, `town`, `sect`): A mossy flagstone pierced clean through by steady raindrops beside a worn iron hammer. Offers Glimpse (`can_cu`), Resonance (+1 tree point), Dao Slip (`can_cu`), or a quiet departure.
