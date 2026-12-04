# 111 · Y Đạo · *Hạnh Lâm Diệu Thủ* (Way of Medicine)

> **Category:** `craft` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_y_med`
> **Road:** Thanh Nang Lộ (`healing_pct` +2.0)
> **Theme stats:** `healing_pct`, `healing_taken_pct`, `health_regen_pct`, `health_regen_inc_pct`, `dan_doc_resist_pct`, `status_resist_pct`, `pill_effect_pct`, `alchemy_success`

## Build directions

1. **Diagnostic Cleanse.** Strip debuffs on pulse or incoming hits, turning every cleanse into Wood stacks and temporary all-resistance.
2. **Restorative Pulse Chain.** Stack healing power and health regeneration scaling to outlast sustained attrition and over-time pressure.
3. **Alchemical Resilience.** Pair pill-toxin resistance and alchemy success with moxa shields triggered whenever health is restored.

## Facets

### 1. Vọng Chẩn (Pulse Diagnosis)
- **Small:** `healing_pct` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Tứ Chẩn (Four Diagnostics): `healing_pct` +2.5 · Bắt Mạch (Read the Pulse): `status_resist_pct` +2.5 · Thấu Bệnh (See the Root): `healing_pct` +1.5, `healing_taken_pct` +1.5
- **Effects:**
  - **Major: Pulse-Reading Cleanse (Vọng Khí Tầm Nguyên).** Every 6 s, cleanse 1 debuff from yourself and restore 2.5% max health.
  - Minor: Physician Steady Pulse (Định Mạch). +10% healing power.
  - Minor: Clear Eye (Minh Nhãn). +10% status resistance.

### 2. Khử Độc (Antidote Cleanse)
- **Small:** `dan_doc_resist_pct` +2.0 · `status_resist_pct` +1.5
- **Stat notables:** Giải Độc Tán (Antidote Powder): `dan_doc_resist_pct` +3.0 · Thanh Huyết (Purify Blood): `status_resist_pct` +2.5 · Hóa Giải (Neutralize): `dan_doc_resist_pct` +2.0, `healing_taken_pct` +1.5
- **Effects:**
  - **Major: Silver-Needle Detox (Ngân Châm Tẩy Độc).** Whenever you cleanse a debuff, gain +12% all resistance for 4 s and 1 Wood buff stack (once per 2 s).
  - Minor: Licorice Root (Cam Thảo). +12% dan_doc resistance.
  - Minor: Expel Miasma (Đuổi Tà). When hit while afflicted by a debuff, cleanse 1 debuff (once per 7 s).

### 3. Hồi Xuân (Spring Renewal)
- **Small:** `health_regen_pct` +1.5 · `health_regen_inc_pct` +1.5
- **Stat notables:** Khô Mộc Phùng Xuân (Spring on Dry Wood): `health_regen_pct` +2.5 · Sinh Cơ (Vital Sprout): `health_regen_inc_pct` +2.5 · Hòa Khí (Gentle Breath): `health_regen_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Jade-Pouch Spring Pulse (Thanh Nang Hồi Xuân).** Every 4 s, heal 2% max health; if below 50% health, heal 4% instead.
  - Minor: Nourish Origin (Dưỡng Nguyên). +15% health regeneration.
  - Minor: Physician Warm Pulse (Hơi Ấm). +12% incoming healing.

### 4. Luyện Đan (Pill Mastery)
- **Small:** `pill_effect_pct` +1.5 · `alchemy_success` +1.5
- **Stat notables:** Thần Nông Dược (Shennong Herbcraft): `pill_effect_pct` +2.5 · Hỏa Hầu Chuẩn (Exact Flame): `alchemy_success` +2.5 · Ngưng Đan (Condense Elixir): `pill_effect_pct` +1.5, `dan_doc_resist_pct` +2.0
- **Effects:**
  - **Major: Dual-Elixir Synergy (Dược Thạch Tương Sinh).** Each time you restore health in combat, gain +8% healing power for 5 s (stacks up to 3 times).
  - Minor: Refined Herb (Tinh Dược). +12% pill effect.
  - Minor: Filter Dregs (Lọc Cặn). +10% alchemy success rate.

### 5. Châm Cứu (Meridian Soothing)
- **Small:** `healing_taken_pct` +1.5 · `healing_pct` +1.5
- **Stat notables:** Thông Kinh Lạc (Unblock Meridians): `healing_taken_pct` +2.5 · Cứu Đắc Kịp (Timely Moxa): `healing_pct` +2.5 · Ôn Dưỡng (Warm Mending): `healing_taken_pct` +1.5, `health_regen_inc_pct` +1.5
- **Effects:**
  - **Major: Moxa Meridian Guard (Ngải Cứu Hộ Mạch).** When healed in combat, gain a 3% max-health shield for 4 s (once per 3 s).
  - Minor: Physician Calm Spirit (An Thần). +10% incoming healing.
  - Minor: Bitter Draught (Thuốc Đắng). Reduce incoming over-time damage by 12%.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Immune to Ten Thousand Poisons (Bách Độc Bất Xâm)** | keystone | When a debuff is applied to you, immediately cleanse 1 debuff (once per 3 s) and gain +25% status resistance | Your attack is reduced by 10% | Khử Độc |
| **Nine-Turn Spring Revival (Cửu Chuyển Hồi Xuân)** | keystone | Once per fight, refuse down, restore 22% max health, and cleanse 2 debuffs | You cannot gain body shield | Hồi Xuân |
| **Apricot Grove Pulse (Hạnh Lâm Tế Thế)** | keystone | Each pulse, restore 1.5% max health and grant +6% all resistance for 3 s (stacks up to 3 times) | Crit damage is reduced by 18% | Vọng Chẩn |

## Rivalries & Synergies

- **Rival:** `y_med` (*Immune to Ten Thousand Poisons*) vs `giam_thach` (*Sunder the Fault Line*) — restorative immunity against surgical structural fracture.
- **Synergies:** Pairs naturally with Wood-element sustain and pill-focused builds.

## World Trial

- **`ev_dao_trial_y_med`** (`on_discover` at `herb_valley`, `sect`, `ruin`): A worn blue-cloth herb satchel beside silver needles and a mortar smelling of licorice root. Offers Glimpse (`y_med`), Resonance (+1 tree point), Dao Slip (`y_med`), or a quiet departure.
