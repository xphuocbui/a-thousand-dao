# 209 · Dung Nham Đạo · *Địa Hỏa Dung Nham* (Way of Molten Magma)

> **Category:** `element` · **Gating:** `{'elements_any': {'hoa': 30, 'tho': 30}}` · **Silhouette:** `sil_dung_nham`
> **Road:** Địa Tâm Lộ (`defense_pct` +2.0)
> **Theme stats:** `defense_pct`, `khi_huyet_pct`, `attack_pct`, `block_rating`, `body_shield_pct`, `resist_pct`, `pierce_pct`, `status_duration_pct`

## Fantasy & Core Loop

Crusted volcanic armor radiating heat haze, molten sunder, and heavy caldera eruptions.

## Facets

### 1. Nham Giáp (Basalt Crust)
- **Small:** `defense_pct` +1.5 · `body_shield_pct` +1.5
- **Stat notables:** Vỏ Đá Đen (Obsidian Shell): `defense_pct` +2.5 · Thân Nham (Basalt Body): `body_shield_pct` +2.5 · Lũy Đá Nóng (Hot Rampart): `defense_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Volcanic Crust (Huyền Nham Hộ Giáp).** At fight start and every 6 s, gain an 8% max HP shield; while shielded, take 12% less damage.
  - Minor: Obsidian Plate (Phiến Đá Hắc Diện). +10% body shield.
  - Minor: Slag Wall (Tường Xỉ). +8 block rating.

### 2. Nóng Chảy (Molten Core)
- **Small:** `attack_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Sức Nặng Dung Nham (Magma Weight): `attack_pct` +2.5 · Xuyên Đá (Stone-Melt): `pierce_pct` +2.5 · Lõi Địa Hỏa (Core Heat): `attack_pct` +1.5, `status_duration_pct` +1.5
- **Effects:**
  - **Major: Magma Sunder (Dung Nham Phá Giáp).** Your hits apply Sundered and Heat Haze for 4 s (once per 2 s).
  - Minor: Molten Weight (Nham Thạch Nặng). +8% attack.
  - Minor: Scorched Seam (Khe Nứt Nóng). +10% pierce.

### 3. Phun Trào (Eruption)
- **Small:** `khi_huyet_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Mạch Khí Sâu (Deep Pressure): `khi_huyet_pct` +2.5 · Bùng Nổ (Volcanic Burst): `attack_pct` +2.5 · Hỏa Sơn (Volcano Heart): `khi_huyet_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Caldera Rupture (Địa Tâm Phun Trào).** When your shield breaks, erupt for a free fire hit (c_trig 0.5) and apply Sundered (once per 3 s).
  - Minor: Underground Pressure (Áp Lực Lòng Đất). Take 6% less damage.
  - Minor: Cinder Vent (Than Hồng Phản Chấn). When you block, deal 30% return damage (once per 1.5 s).

### 4. Địa Mạch (Tectonic Vein)
- **Small:** `resist_pct` +1.5 · `status_duration_pct` +1.5
- **Stat notables:** Bền Bỉ Địa Tâm (Earth Endurance): `resist_pct` +2.5 · Nguội Chậm (Slow Cooling): `status_duration_pct` +2.5 · Vững Như Núi (Mountain Anchor): `resist_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Tectonic Steadiness (Địa Mạch Bất Động).** While above 50% HP, gain +15% resist and immovable poise.
  - Minor: Lingering Magma (Nhiệt Tàn Dai Dẳng). +10% status duration.
  - Minor: Forge Hearth (Lò Rèn Địa Hỏa). +10% artifact refining success.

### 5. Tro Tàn (Volcanic Ash)
- **Small:** `defense_pct` +1.5 · `khi_huyet_pct` +1.0
- **Stat notables:** Lớp Tro Dày (Ash Mantle): `defense_pct` +2.5 · Khí Tro Bền (Ash Reserve): `khi_huyet_pct` +2.5 · Tro Ấm (Warm Cinder): `resist_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Smoldering Ash (Tro Tàn Ăn Mòn).** When hit, apply Eroded to the attacker for 4 s (once per 2 s).
  - Minor: Ash Blanket (Phủ Tro). +10% resist.
  - Minor: Ember Reserve (Than Ủ). On pulse while below 40% HP, heal 2% max HP (once per 2 s).

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Living Magma Mantle (Dung Nham Hộ Thể)** | keystone | While you have a shield, attackers take 45% return damage when they hit you (once per 0.8 s). | Your basic speed is reduced by 15% | Nham Giáp |
| **Tectonic Crucible (Lò Luyện Địa Tâm)** | keystone | Against Sundered foes, your arts deal +25% damage and bypass 20% shield. | Your evade is reduced to 0% | Nóng Chảy |
| **World-Cracking Eruption (Khai Thiên Phun Trào)** | keystone | Every 5th art fired triggers a molten eruption (c_trig 0.6) applying Sundered and Heat Haze. | Your art linh lực cost is increased by 15% | Phun Trào |

## Rivalries & Synergies

- **Rival:** `hong_thuy` (*World-Drowning Deluge*) vs `dung_nham` (*Living Magma Mantle*)

## World Trial

- **`ev_dao_trial_dung_nham`** (`on_fight_end` at `volcano`, `mountain`, `ruin`): Khe nứt dung nham dưới lớp đá hắc diện. Offers Glimpse (`dung_nham`), Resonance (+1 tree point), Dao Slip (`dung_nham`), or a quiet departure.
