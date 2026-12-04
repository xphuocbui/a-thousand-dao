# 210 · Chướng Khí Đạo · *U Minh Chướng Lệ* (Way of Miasma & Blight)

> **Category:** `element` · **Gating:** `{'elements': {'moc': 30}}` · **Silhouette:** `sil_chuong_khi`
> **Road:** Độc Chướng Lộ (`status_duration_pct` +2.0)
> **Theme stats:** `status_duration_pct`, `stack_effect_pct`, `dan_doc_resist_pct`, `evade_pct`, `resist_pen_pct`, `accuracy_pct`, `healing_taken_pct`, `status_resist_pct`

## Fantasy & Core Loop

Toxic fogged mist choking enemy healing and stamina while spreading withering rot.

## Facets

### 1. Sương Độc (Toxic Fog)
- **Small:** `status_duration_pct` +1.5 · `evade_pct` +1.0
- **Stat notables:** Khói Độc Lâu Tan (Lingering Vapor): `status_duration_pct` +2.5 · Ẩn Thân Đầm Lầy (Swamp Step): `evade_pct` +2.0 · Sương Mù Đặc (Thick Fog): `status_duration_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Miasma Shroud (Màn Chướng Độc).** At fight start and every 5 s, apply Fogged for 3 s; gain +10% evade against Fogged foes.
  - Minor: Persistent Vapor (Hơi Độc Vấn Vương). +12% status duration.
  - Minor: Marsh Footing (Bước Đầm Lầy). +6% evade.

### 2. Ăn Mòn (Blighted Rot)
- **Small:** `stack_effect_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Độc Tính Sâu (Venom Potency): `stack_effect_pct` +2.5 · Thấm Mòn (Corrosive Seam): `resist_pen_pct` +2.5 · Mục Nát (Rotting Touch): `stack_effect_pct` +1.5, `status_duration_pct` +1.5
- **Effects:**
  - **Major: Festering Blight (Chướng Lệ Mục Nát).** Hits against Fogged or Withering foes apply Corpse Rot for 4 s (once per 2 s).
  - Minor: Concentrated Venom (Nọc Độc Đậm). +10% stack effect.
  - Minor: Rotting Seam (Mòn Giáp). +10% resist penetration.

### 3. Ngạt Khí (Choking Mist)
- **Small:** `accuracy_pct` +1.5 · `status_duration_pct` +1.5
- **Stat notables:** Hơi Ngạt (Stifling Air): `status_duration_pct` +2.5 · Nhắm Trong Sương (Mist Aim): `accuracy_pct` +2.5 · Khó Thở (Tight Chest): `accuracy_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Choking Haze (Chướng Khí Ngạt Thở).** On pulse, if foe has Fogged, apply Heavy Breath for 3 s and burn 2% foe max linh lực (once per 2.5 s).
  - Minor: Stifled Recovery (Héo Mòn Sinh Cơ). Your hits apply Withering for 4 s (once per 2 s).
  - Minor: Noxious Breath (Hít Phải Độc). +10% accuracy.

### 4. Độc Thân (Blighted Immunity)
- **Small:** `dan_doc_resist_pct` +2.0 · `status_resist_pct` +1.5
- **Stat notables:** Kháng Độc Tố (Toxin Immunity): `dan_doc_resist_pct` +3.0 · Tĩnh Tâm Trước Độc (Plague Calm): `status_resist_pct` +2.5 · Thân Bách Độc (Blight Body): `dan_doc_resist_pct` +2.0, `healing_taken_pct` +1.5
- **Effects:**
  - **Major: Plague-Tempered (Bách Độc Bất Xâm).** +15% status resist; whenever you cleanse a debuff, gain +8% stack effect for 4 s.
  - Minor: Bitter Bile (Mật Đắng). +15% poison resist.
  - Minor: Marsh Forager (Hái Độc Luyện Đan). +8% alchemy success.

### 5. Tàn Phai (Withering Decay)
- **Small:** `healing_taken_pct` +1.5 · `stack_effect_pct` +1.5
- **Stat notables:** Hút Sinh Lực (Rot Absorption): `healing_taken_pct` +2.5 · Độc Héo (Withering Bite): `stack_effect_pct` +2.5 · Tàn Lụi (Decay Echo): `status_duration_pct` +1.5, `stack_effect_pct` +1.5
- **Effects:**
  - **Major: Leeching Miasma (Hút Khí Chướng Độc).** When you deal tick damage, heal 1.5% max HP (once per 2 s).
  - Minor: Rot-Fed (Dưỡng Từ Độc). +8% healing taken.
  - Minor: Dying Echo (Dư Âm Tàn Phai). Deal +12% damage against foes affected by Withering.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Endless Bog Miasma (Vạn Độc Mê Chướng)** | keystone | Fogged lasts 50% longer on foes and reduces their accuracy by 15%. | Your direct hit damage is reduced by 12% | Sương Độc |
| **Plague-Bearer's Bloom (Ôn Dịch Sinh Hoa)** | keystone | Corpse Rot and Withering deal +25% tick damage. | Your max shield capacity is reduced by 20% | Ăn Mòn |
| **Suffocating Mire (Đầm Lầy Ngạt Thở)** | keystone | Foes with Heavy Breath suffer -30% healing taken and -15% linh lực regen. | Your crit damage is reduced by 25% | Ngạt Khí |

## Rivalries & Synergies

- **Rival:** `tinh_van` (*Immortal Nebula Sanctuary*) vs `chuong_khi` (*Endless Bog Miasma*)

## World Trial

- **`ev_dao_trial_chuong_khi`** (`on_secret_realm` at `swamp`, `forest`, `ruin`): Đầm lầy chướng khí không một tiếng chim. Offers Glimpse (`chuong_khi`), Resonance (+1 tree point), Dao Slip (`chuong_khi`), or a quiet departure.
