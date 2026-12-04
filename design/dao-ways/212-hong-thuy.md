# 212 · Hồng Thủy Đạo · *Hồng Thủy Thao Thiên* (Way of the Deluge)

> **Category:** `element` · **Gating:** `{'elements': {'thuy': 30}}` · **Silhouette:** `sil_hong_thuy`
> **Road:** Hồng Lưu Lộ (`healing_pct` +2.0)
> **Theme stats:** `healing_pct`, `linh_luc_regen_pct`, `status_duration_pct`, `defense_pct`, `pierce_pct`, `khi_huyet_pct`, `status_resist_pct`, `art_cost_pct`

## Fantasy & Core Loop

Sweeping floodwater drowning enemy haste, washing off buffs, and surging with relentless tides.

## Facets

### 1. Cuồng Lưu (Surging Current)
- **Small:** `pierce_pct` +1.5 · `status_duration_pct` +1.5
- **Stat notables:** Sóng Xô (Rushing Wave): `pierce_pct` +2.5 · Dòng Chảy Sâu (Deep Current): `status_duration_pct` +2.5 · Thủy Thế (Tidal Force): `pierce_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Tidal Undertow (Hồng Thủy Nhấn Chìm).** Every 4 hits apply Drowned for 3 s, slowing enemy haste.
  - Minor: Wave Crest (Đầu Sóng). +10% pierce.
  - Minor: Abyssal Flow (Nước Sâu). +10% status duration.

### 2. Tẩy Trần (Cleansing Flood)
- **Small:** `status_resist_pct` +1.5 · `healing_pct` +1.5
- **Stat notables:** Suối Trong (Pure Spring): `status_resist_pct` +2.5 · Nước Rửa Sạch (Cleansing Tide): `healing_pct` +2.5 · Tâm Như Nước (Water Calm): `status_resist_pct` +1.5, `linh_luc_regen_pct` +1.5
- **Effects:**
  - **Major: Wash Away (Hồng Lưu Tẩy Trược).** When you fire an art, strip 1 buff from the foe and cleanse 1 debuff from yourself (once per 2.5 s).
  - Minor: Clear Spring (Tuyền Thủy). +10% status resist.
  - Minor: Flooded Calm (Nước Ngọt Dịu). +10% healing.

### 3. Ngập Lụt (Drowning Depth)
- **Small:** `defense_pct` +1.5 · `khi_huyet_pct` +1.5
- **Stat notables:** Sức Nặng Biển Sâu (Sunken Weight): `defense_pct` +2.5 · Hồ Chứa Khí (Tidal Reservoir): `khi_huyet_pct` +2.5 · Biển Lặng (Deep Sea): `defense_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Abyssal Swell (Uyên Hải Áp Đảo).** Against Drowned foes, your hits apply Heavy Breath for 3 s (once per 2 s) and you take 10% less damage.
  - Minor: Ocean Floor (Đáy Biển). Take 6% less damage.
  - Minor: Oceanic Volume (Hải Lượng). +8% resist.

### 4. Triền Miên (Endless Tide)
- **Small:** `linh_luc_regen_pct` +1.5 · `art_cost_pct` +1.5
- **Stat notables:** Dòng Suối Bất Tận (Steady Brook): `linh_luc_regen_pct` +2.5 · Tiết Thủy (Fluid Cost): `art_cost_pct` +2.5 · Thủy Triều Lên (Rising Tide): `linh_luc_regen_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Ebb and Flow (Thủy Triều Bất Tận).** +15% linh lực regen; every 5 s gain a 6% max HP tidal shield.
  - Minor: Underground Stream (Mạch Nước Ngầm). +10% linh lực regen.
  - Minor: River Navigation (Thuận Dòng). +10% travel speed.

### 5. Vỡ Bờ (Breaking the Levee)
- **Small:** `healing_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Đợt Sóng Dâng (Crest Surge): `healing_pct` +2.5 · Thủy Đao (Water-Cut): `pierce_pct` +2.5 · Phá Đê (Breach Wave): `pierce_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Levee Breach (Hồng Thủy Phá Đê).** Whenever you strip a foe buff, unleash a free water surge hit (c_trig 0.4, once per 2 s).
  - Minor: Whitecap (Sóng Bạc Đầu). +8% healing.
  - Minor: Tidal Shear (Sóng Cắt Đá). +8% armor penetration.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **World-Drowning Deluge (Thao Thiên Hồng Thủy)** | keystone | Drowned foes deal 12% less damage and take +15% water damage from your arts. | Your crit chance cannot exceed 25% | Cuồng Lưu |
| **Grand River Purification (Đại Giang Tẩy Tịnh)** | keystone | Every 6 s, automatically strip 1 buff from the foe and cleanse 1 debuff from yourself. | Your single-hit damage is reduced by 15% | Tẩy Trần |
| **Undying Sea-Tide (Bất Diệt Hải Triều)** | keystone | When reduced below 35% HP, gain an 18% max HP shield and apply Drowned for 4 s (once per fight). | Cannot use fire-element arts | Ngập Lụt |

## Rivalries & Synergies

- **Rival:** `dung_nham` (*Living Magma Mantle*) vs `hong_thuy` (*World-Drowning Deluge*)

## World Trial

- **`ev_dao_trial_hong_thuy`** (`on_arrive` at `river`, `lake`, `coast`): Đập cổ vỡ bờ giữa mùa nước lũ. Offers Glimpse (`hong_thuy`), Resonance (+1 tree point), Dao Slip (`hong_thuy`), or a quiet departure.
