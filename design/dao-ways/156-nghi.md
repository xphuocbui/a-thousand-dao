# 156 · Nghi Đạo · *Nghi Hoặc Phá Vọng* (Way of Creative Doubt)

> **Category:** `soul` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_nghi`
> **Road:** Biện Nghi Lộ (`ngo_tinh` +2.0)
> **Theme stats:** `ngo_tinh`, `accuracy_pct`, `resist_pct`, `soul_res_pct`, `status_resist_pct`, `pierce_pct`, `defense_pct`, `tam_ma_resist_pct`

## Build directions

1. **Scrutiny Counter-Probe.** Stack Scrutiny whenever enemies cast arts, then cash out for +25% hit damage and Off-Guard.
2. **Expose & Strip.** Inflict Exposed and strip enemy buffs on hit and crit while piercing through ward shields.
3. **Anti-Crit Skepticism.** Cap incoming enemy crit damage and blunt spell/soul bursts while maintaining linh lực.

## Facets

### 1. Thẩm Vấn (Keen Scrutiny)
- **Small:** `accuracy_pct` +1.5 · `ngo_tinh` +1.5
- **Stat notables:** Nhìn Thấu (See Through): `accuracy_pct` +2.5 · Suy Xét (Measure Twice): `ngo_tinh` +2.5 · Soi Khe Hở (Probe the Seam): `accuracy_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Doubtful Eye (Nghi Nhãn Phá Huyễn).** Your hits gain +15% accuracy and apply Exposed for 3 s (once per 5 s), stripping 1 buff on hit.
  - Minor: Question the Image (Không Tin Mắt). +12% accuracy.
  - Minor: Sharp Inquiry (Tư Duy Sắc Bén). +4 Comprehension.

### 2. Phản Biện (Counter-Inquiry)
- **Small:** `resist_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Bắt Nhịp Địch (Read the Cadence): `resist_pct` +2.5 · Phòng Bị Kín (Guarded Stance): `defense_pct` +2.5 · Đoán Chiêu (Anticipate): `resist_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Punish Predictability (Thức Phá Trùng Chiêu).** When the foe fires an art, gain 1 Scrutiny stack (cap 4); at 3+ stacks, your next hit deals +25% damage and applies Off-Guard for 2.5 s.
  - Minor: Wary Guard (Đề Phòng). +8% defense.
  - Minor: Spell Skeptic (Kháng Pháp Môn). +10% resist.

### 3. Tiết Chế (Blunting Extremes)
- **Small:** `defense_pct` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Át Bạo Kích (Blunt the Spike): `defense_pct` +2.5 · Hoài Nghi Hồn Lực (Doubt the Spirit): `soul_res_pct` +2.5 · Chặn Thế Mạnh (Dampen the Surge): `defense_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Skeptical Dampening (Nghi Tâm Át Bạo).** Cap incoming crit damage and reduce incoming damage by 10% while you have at least 1 Scrutiny stack.
  - Minor: Uncharmed (Không Bị Mê Hoặc). +10% soul resistance.
  - Minor: Filter Noise (Lọc Nhiễu). +10% status resistance.

### 4. Xuyên Thấu (Piercing Pretense)
- **Small:** `pierce_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Phá Ngụy Trang (Strip Pretense): `pierce_pct` +2.5 · Mũi Nhọn Hoài Nghi (Pointed Doubt): `accuracy_pct` +2.0, `pierce_pct` +1.5 · Xé Màn Sương (Part the Fog): `status_resist_pct` +1.5, `tam_ma_resist_pct` +1.5
- **Effects:**
  - **Major: Expose the Truth (Vạch Trần Chân Tướng).** Against foes with Exposed or Off-Guard, your hits gain +20% pierce and +15% ward bypass.
  - Minor: Direct Probe (Đâm Thẳng). +8% pierce.
  - Minor: Critical Study (Biện Chứng Đạo Kinh). +6% technique mastery speed.

### 5. Tỉnh Ngộ (Awakened Clarity)
- **Small:** `tam_ma_resist_pct` +1.5 · `ngo_tinh` +1.5
- **Stat notables:** Phá Mê Chướng (Break Delusion): `tam_ma_resist_pct` +2.5 · Sáng Suốt (Lucid Mind): `ngo_tinh` +2.5 · Vững Lý Trí (Firm Reason): `soul_res_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Doubt Breeds Insight (Nghi Sinh Đại Ngộ).** When you resist or cleanse a status, restore 2.5% max linh lực and gain +10% accuracy for 4 s.
  - Minor: Resist Illusion (Kháng Huyễn Cảnh). +12% heart demon resistance.
  - Minor: Scrutinize Ruins (Khám Phá Bí Ẩn). +8% encounter luck.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **All Appearances Are Hollow (Vạn Tượng Giai Hư)** | keystone | Your hits ignore 30% of foe ward shields and strip 1 buff on crit (once per 1.5 s) | Your own ward shield strength is reduced by 20% | Thẩm Vấn |
| **Break Form Through Doubt (Dĩ Nghi Phá Chiêu)** | keystone | Each time the foe fires an art, fire a sharp counter-probe hit (`c_trig` 0.4, once per 2.5 s) and apply 1 Slackened Soul stack | Your art speed is reduced by 10% | Phản Biện |
| **Disbelieve All Spells (Bất Tín Vạn Pháp)** | keystone | Reduce incoming spell and soul damage by 18% while above 40% linh lực | Your elemental affinity bonus is halved | Tiết Chế |

## Rivalries & Synergies

- **Rival:** `nghi` (*All Appearances Are Hollow*) vs `vong_delusion` (*Truth and Illusion Indistinguishable*) — piercing scrutiny vs waking dream illusion.
- **Synergies:** Pairs naturally with accuracy, pierce, and anti-caster counter builds.

## World Trial

- **`ev_dao_trial_nghi`** (`on_secret_realm` at `ruin`, `secret_realm`, `sect`): Two contradicting waystones in a fog-bound fork, both bearing subtle forged chisel marks. Offers Glimpse (`nghi`), Resonance (+1 tree point), Dao Slip (`nghi`), or a quiet departure.
