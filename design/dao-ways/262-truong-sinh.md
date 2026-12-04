# 262 · Trường Sinh Đạo · *Vạn Cổ Trường Thanh* (Way of Longevity)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_truong_sinh`
> **Road:** Trường Sinh Lộ (`lifespan_pct` +2.0)
> **Theme stats:** `lifespan_pct`, `health_regen_pct`, `health_regen_inc_pct`, `khi_huyet_pct`, `healing_pct`, `healing_taken_pct`, `linh_luc_regen_inc_pct`, `dan_doc_resist_pct`

## Build directions

1. **Evergreen Vitality.** Stack health regeneration rate, healing taken, and Wood buffs on periodic pulses to outlast frantic duels.
2. **Pure Vessel.** Automatically cleanse debuffs every 5–6 s while resisting pill toxicity and status ailments.
3. **Second Spring.** Use `Second Spring of Life` to survive lethal blows and recover over subsequent pulses.

## Facets

### 1. Dưỡng Thọ (Preserving Lifespan)
- **Small:** `lifespan_pct` +1.5 · `khi_huyet_pct` +1.5
- **Stat notables:** Thọ Nguyên (Long Years): `lifespan_pct` +2.5 · Khí Huyết Dồi Dào (Full Vitality): `khi_huyet_pct` +2.5 · Gốc Rễ Bền (Deep Roots): `lifespan_pct` +1.5, `healing_taken_pct` +1.5
- **Effects:**
  - **Major: Deep-Rooted Vitality (Thọ Nguyên Thâm Hậu).** Gain +12% max health and +10% healing taken.
  - Minor: Pine-Crane Breath (Tùng Hạc Dưỡng Sinh). +10% lifespan.
  - Minor: Deep Marrow (Tủy Đầy). +8% max health.

### 2. Hồi Xuân (Returning Spring)
- **Small:** `health_regen_pct` +1.5 · `health_regen_inc_pct` +1.5
- **Stat notables:** Xuân Sinh (Spring Growth): `health_regen_pct` +2.5 · Sinh Khí Miên Man (Endless Sap): `health_regen_inc_pct` +2.5 · Cành Xanh (Green Bough): `health_regen_inc_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Evergreen Pulse (Vạn Cổ Hồi Xuân).** Every 4 s, restore 2.5% max health and gain 1 Wood buff stack.
  - Minor: Spring Sap (Nhựa Xuân). +15% health regeneration.
  - Minor: Living Bark (Vỏ Sống). +12% health regeneration rate.

### 3. Thanh Độc (Pure Vessels)
- **Small:** `dan_doc_resist_pct` +1.5 · `healing_taken_pct` +1.5
- **Stat notables:** Trừ Độc (Clear Toxicity): `dan_doc_resist_pct` +2.5 · Mạch Sạch (Clean Vessels): `healing_taken_pct` +2.5 · Lọc Khí (Pure Breath): `dan_doc_resist_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Purify the Meridians (Thanh Độc Dưỡng Mạch).** Every 6 s, cleanse 1 debuff and restore 2% max health.
  - Minor: Pure Pill Absorption (Hòa Dược). +10% pill toxicity resistance.
  - Minor: Evergreen Mend (Khí Hòa). +10% healing taken.

### 4. Túc Khí (Abundant Qi)
- **Small:** `linh_luc_regen_inc_pct` +1.5 · `healing_pct` +1.5
- **Stat notables:** Hơi Dài (Deep Inhalation): `linh_luc_regen_inc_pct` +2.5 · Dưỡng Khí (Nourish Qi): `healing_pct` +2.5 · Miên Trường (Unbroken Stream): `linh_luc_regen_inc_pct` +1.5, `health_regen_inc_pct` +1.5
- **Effects:**
  - **Major: Unending Breath (Khí Tức Miên Trường).** Every 5 s, restore 3% max linh lực and gain +8% healing for 4 s.
  - Minor: Long Exhale (Hơi Dài Miên Trường). +12% linh lực regeneration rate.
  - Minor: Nourishing Dew (Cam Lộ). +10% healing.

### 5. Bất Lão (Ageless Poise)
- **Small:** `lifespan_pct` +1.5 · `health_regen_inc_pct` +1.5
- **Stat notables:** Tùng Bách (Evergreen Pine): `lifespan_pct` +2.5 · Bất Suy (Unfading): `health_regen_inc_pct` +2.5 · Trường Cửu (Long-Lasting): `khi_huyet_pct` +1.5, `healing_taken_pct` +1.5
- **Effects:**
  - **Major: Outlast the Duel (Trường Cửu Bất Suy).** After 10 s of combat, gain +12% damage dampening and +15% health regeneration rate.
  - Minor: Evergreen Needle (Lá Thông Xanh). +10% status resistance.
  - Minor: Quiet Longevity (Trường Thọ). +10% pill effect during cultivation.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Immortal Pine Longevity (Tùng Bách Trường Thanh)** | keystone | Gain +25% health regeneration rate and +20% healing taken; every 4 s restore 3% max health | Reduces critical damage by 15% | Dưỡng Thọ |
| **Second Spring of Life (Khô Mộc Phùng Xuân)** | keystone | Once per fight, refuse down with 18% max health and heal 4% max health every 3 s for 9 s | Reduces attack by 10% | Hồi Xuân |
| **Untainted Vessel of Longevity (Vô Cấu Trường Sinh)** | keystone | Gain +20% status resistance and +15% all resistances; every 5 s cleanse 1 debuff and gain 1 Wood buff stack | Reduces basic speed by 10% | Thanh Độc |

## Rivalries & Synergies

- **Rival:** `truong_sinh` (*Second Spring of Life*) vs `nhan_tinh` (*Mortal Ties Unbroken*) — solitary evergreen longevity vs mortal warmth clinging to shared ties.
- **Synergies:** Pairs naturally with Wood-element, alchemy, and sustained defensive builds.

## World Trial

- **`ev_dao_trial_truong_sinh`** (`on_discover` at `forest`, `mountain`, `herb_valley`): An ancient evergreen pine thriving on a snowy ridge with warm sap nourishing fresh shoots. Offers Glimpse (`truong_sinh`), Resonance (+1 tree point), Dao Slip (`truong_sinh`), or a quiet departure.
