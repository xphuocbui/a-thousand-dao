# 186 · Ngũ Tạng Đạo · *Ngũ Phủ Kim Chung* (Way of the Five Viscera)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_ngu_tang`
> **Road:** Ngũ Tạng Lộ (`khi_huyet_pct` +2.5)
> **Theme stats:** `khi_huyet_pct`, `health_regen_pct`, `health_regen_inc_pct`, `defense_pct`, `dan_doc_resist_pct`, `status_resist_pct`, `healing_taken_pct`, `resist_pct`

## Build directions

1. **Iron Viscera.** Stack tick-damage reduction, max-health, and single-hit damage caps to survive burst and DoT pressure alike.
2. **Detoxification & Wellspring.** Cleanse internal debuffs on regular pulses while boosting regeneration below 60% health.
3. **Five-Organ Harmony.** Cycle Harmony stacks into periodic heals, shields, and resistance surges.

## Facets

### 1. Tâm Thần (Heart Spirit)
- **Small:** `khi_huyet_pct` +2.0 · `healing_taken_pct` +1.5
- **Stat notables:** Tâm Mạch Vững (Steady Heart): `khi_huyet_pct` +3.0 · Huyết Dưỡng (Nourished Blood): `healing_taken_pct` +2.5 · An Thần (Calm Spirit): `khi_huyet_pct` +2.0, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Steady Heart Temple (Tâm Hỏa An Định).** Gain +12% max health and +12% healing taken.
  - Minor: Robust Blood (Tráng Huyết). +8% max health.
  - Minor: Calm Pulse (Tĩnh Tâm). +10% status resistance.

### 2. Can Tỳ (Liver & Spleen)
- **Small:** `dan_doc_resist_pct` +2.0 · `status_resist_pct` +1.5
- **Stat notables:** Can Giải Độc (Liver Detox): `dan_doc_resist_pct` +3.0 · Tỳ Vận Hóa (Spleen Vitalization): `health_regen_inc_pct` +2.5 · Kiện Tỳ (Fortified Spleen): `status_resist_pct` +2.0, `khi_huyet_pct` +2.0
- **Effects:**
  - **Major: Liver-Spleen Purification (Can Tỳ Tương Trợ).** Every 6 s, cleanse 1 debuff and restore 2% max health.
  - Minor: Visceral Antitoxin (Kháng Độc Tạng). +15% dan toxicity resistance.
  - Minor: Nurtured Spleen (Dưỡng Tỳ Vị). +12% health regeneration.

### 3. Phế Thận (Lung & Kidney)
- **Small:** `health_regen_pct` +2.0 · `health_regen_inc_pct` +2.0
- **Stat notables:** Thận Tinh (Kidney Essence): `health_regen_pct` +3.0 · Phế Khí (Lung Breath): `health_regen_inc_pct` +3.0 · Sinh Tinh (Vital Spring): `health_regen_pct` +2.0, `healing_taken_pct` +1.5
- **Effects:**
  - **Major: Lung-Kidney Wellspring (Phế Thận Song Bổ).** While below 60% health, gain +40% health regeneration and +12% all resistances.
  - Minor: Replenish Origin (Bồi Nguyên). +15% health regeneration.
  - Minor: Enduring Longevity (Thọ Nguyên Bền Bỉ). +8% healing taken.

### 4. Nội Giáp (Visceral Armor)
- **Small:** `defense_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Hộ Tạng (Organ Ward): `defense_pct` +2.5 · Kiên Cố (Internal Bastion): `resist_pct` +2.5 · Chịu Đòn (Heavy Endurance): `defense_pct` +1.5, `khi_huyet_pct` +2.0
- **Effects:**
  - **Major: Hardened Viscera (Nội Tạng Kiên Cố).** +10% damage dampening and +18% tick damage reduction.
  - Minor: Dense Frame (Da Dày Xương Chắc). +10% defense.
  - Minor: Injury Guard (Kháng Ngoại Thương). +8% all resistances.

### 5. Ngũ Hành Hòa (Five-Organ Harmony)
- **Small:** `khi_huyet_pct` +2.0 · `resist_pct` +1.5
- **Stat notables:** Ngũ Khí Triều Nguyên (Five Breaths Converge): `resist_pct` +2.5 · Điều Hòa (Harmonize): `health_regen_inc_pct` +2.5 · Cân Bằng Tạng Phủ (Balanced Temple): `khi_huyet_pct` +2.0, `defense_pct` +1.5
- **Effects:**
  - **Major: Five-Organ Circulation (Ngũ Tạng Tuần Hoàn).** Every 3 pulses build 1 Harmony stack (cap 5); at 5 stacks, consume them to heal 5% max health and gain a 5% max-health shield for 4 s.
  - Minor: Gentle Care (Điều Dưỡng). +10% pill effect.
  - Minor: Inner Rest (An Dưỡng Nội Thân). +10% post-fight vitality recovery.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Five-Temple Iron Viscera (Ngũ Tạng Kim Chung)** | keystone | Tick damage taken is reduced by 30% and no single hit can exceed 28% of your max health | Evade chance is reduced by 15% | Nội Giáp |
| **Pure Visceral Detoxification (Thanh Tạng Giải Độc)** | keystone | Every 4 s, cleanse 1 debuff and heal 2.5% max health | Attack damage is reduced by 15% | Can Tỳ |
| **Five-Organ Resonance (Ngũ Tạng Cộng Hưởng)** | keystone | Every 5 pulses, heal 5% max health, restore 5% max linh lực, and gain +12% all resistances for 4 s | Art speed is reduced by 12% | Ngũ Hành Hòa |

## Rivalries & Synergies

- **Rival:** `ngu_tang` (*Five-Temple Iron Viscera*) vs `cuc_canh` (*Thin-Line Ascension*) — unyielding internal preservation vs glass-cannon brinkmanship.
- **Synergies:** Pairs naturally with alchemy/pill builds and attrition defense trees.

## World Trial

- **`ev_dao_trial_ngu_tang`** (`on_discover` at `herb_valley`, `ruin`, `temple`): Five bronze apothecary cauldrons arranged in the five directions, still fragrant with calm herbs. Offers Glimpse (`ngu_tang`), Resonance (+1 tree point), Dao Slip (`ngu_tang`), or a respectful departure.
