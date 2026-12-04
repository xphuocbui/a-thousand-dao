# 170 · Hiếu Sinh Đạo · *Thượng Thiên Hiếu Sinh* (Way of Reverence for Life)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_hieu_sinh`
> **Road:** Sinh Sinh Lộ (`healing_pct` +2.0)
> **Theme stats:** `healing_pct`, `healing_taken_pct`, `health_regen_pct`, `health_regen_inc_pct`, `khi_huyet_pct`, `lifespan_pct`, `body_shield_pct`, `herb_growth_pct`

## Build directions

1. **Overflow Dew Shields.** Stack healing power and regen so excess healing continuously converts into protective shields.
2. **Wound Soothing & Cleanse.** Trigger emergency heals and debuff cleansing when wounded or healed, keeping your health bar clean.
3. **Refuse the Final Breath.** Anchor survival with `refuse_down` and high damage dampening to outlast lethal bursts.

## Facets

### 1. Dưỡng Sinh (Nurturing Life)
- **Small:** `healing_pct` +1.5 · `health_regen_pct` +1.5
- **Stat notables:** Sinh Khí (Vital Breath): `healing_pct` +2.5 · Dưỡng Mạch (Tend the Pulse): `health_regen_pct` +2.5 · Thịnh Huyết (Full Vitality): `khi_huyet_pct` +1.5, `health_regen_inc_pct` +1.5
- **Effects:**
  - **Major: Ceaseless Vitality (Sinh Sinh Bất Tức).** Gain +20% healing dealt and +25% health regen increase.
  - Minor: Living Spring Water (Nước Nguồn). +10% healing dealt.
  - Minor: Warm Pulse (Mạch Ấm). +12% health regen.

### 2. Trân Sinh (Overflow Shield)
- **Small:** `body_shield_pct` +1.5 · `healing_taken_pct` +1.5
- **Stat notables:** Cam Lộ (Sweet Dew): `healing_taken_pct` +2.5 · Hộ Sinh (Life Shield): `body_shield_pct` +2.5 · Tụ Sinh (Gather Overflow): `healing_pct` +1.5, `body_shield_pct` +1.5
- **Effects:**
  - **Major: Overflow Dew Shield (Cam Lộ Hóa Thuẫn).** When your healing overflows max HP, gain a shield equal to 5% max HP for 4 s (once per 1.5 s).
  - Minor: Keep the Spare Drop (Giữ Giọt Dư). +10% healing taken.
  - Minor: Vital Shell (Vỏ Sinh Khí). +10% body shield.

### 3. Vuốt Ve (Wound Soothing)
- **Small:** `health_regen_inc_pct` +1.5 · `herb_growth_pct` +1.0
- **Stat notables:** An Thương (Soothe the Cut): `health_regen_inc_pct` +2.5 · Hái Thảo (Tend the Herbs): `herb_growth_pct` +2.5 · Dịu Đau (Ease the Ache): `healing_taken_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Rescue in Peril (Cứu Khổ Phù Nguy).** When wounded below 40% HP, heal 8% max HP and cleanse 1 debuff (once per 8 s).
  - Minor: Wash the Wound (Rửa Vết Thương). When a heal restores HP, cleanse 1 debuff (once per 6 s).
  - Minor: Lush Herb Garden (Vườn Thuốc Xanh). +12% herb growth speed in the herb field.

### 4. Bất Sát (Refusal of Slaughter)
- **Small:** `khi_huyet_pct` +1.5 · `healing_taken_pct` +1.0
- **Stat notables:** Từ Bi (Merciful Guard): `khi_huyet_pct` +2.5 · Hóa Giải (Soften the Blow): `body_shield_pct` +2.0, `healing_taken_pct` +1.0 · Nhân Tâm (Humane Heart): `healing_pct` +1.5, `health_regen_pct` +1.5
- **Effects:**
  - **Major: Heaven Cherishes Life (Thượng Thiên Hiếu Sinh).** While above 50% HP, reduce incoming damage by 15% and gain +12% status resist.
  - Minor: Unwilling to Slay (Không Tranh Sát). Reduce incoming damage by 6%.
  - Minor: Preserve the Living (Giữ Mạng). +10% status resist.

### 5. Trường Sinh (Longevity)
- **Small:** `lifespan_pct` +1.5 · `khi_huyet_pct` +1.5
- **Stat notables:** Diên Niên (Extended Years): `lifespan_pct` +2.5 · Cố Bản (Anchor the Root): `khi_huyet_pct` +2.5 · Trường Cửu (Lasting Breath): `lifespan_pct` +1.5, `health_regen_pct` +1.5
- **Effects:**
  - **Major: Extend the Mortal Thread (Tục Mệnh Diên Niên).** Once per fight, refuse defeat at 0 HP and recover 20% max HP plus a 10% max HP shield.
  - Minor: Abundant Blood (Khí Huyết Dồi Dào). Gain +12% heal cap.
  - Minor: Tenacious Pulse (Nhịp Sống Dai). Every 5 pulses heal 3% max HP.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Overflowing Dew Bastion (Cam Lộ Hộ Thân)** | keystone | On heal overflow, gain an 8% max HP shield and +10% resist for 4 s (once per 2 s) | Your direct damage dealt is reduced by 15% | Trân Sinh |
| **Vow of Non-Slaughter (Hiếu Sinh Bất Sát Giới)** | keystone | Take 18% less damage from all sources and gain +20% healing taken | Your critical damage multiplier is reduced by 30% | Bất Sát |
| **Refuse the Final Breath (Nghịch Thiên Tục Mệnh)** | keystone | Once per fight, refuse defeat with 30% max HP, cleanse all debuffs, and gain a 15% max HP shield | Your art cost reduction is lowered by 15% | Trường Sinh |

## Rivalries & Synergies

- **Rival:** `hieu_sinh` (*Vow of Non-Slaughter*) vs `trung_nghia` (*Righteous Retribution*) — merciful refusal of slaughter versus fierce counter-striking retribution.
- **Synergies:** Pairs naturally with `do_the` for cleansing/healing sustain or `tang_thuong` for unbreakable attrition.

## World Trial

- **`ev_dao_trial_hieu_sinh`** (`on_fight_end` at `herb_valley`, `forest`, `village`): A tender green sprout pushing up through scorched grass after combat. Offers Glimpse (`hieu_sinh`), Resonance (+1 tree point), Dao Slip (`hieu_sinh`), or a quiet departure.
