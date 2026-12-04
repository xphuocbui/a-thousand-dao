# 187 · Thần Thông Đạo · *Thần Thông Quảng Đại* (Way of Miraculous Arts)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_than_thong`
> **Road:** Thần Thông Lộ (`attack_pct` +2.0)
> **Theme stats:** `attack_pct`, `element_affinity_pct`, `pierce_pct`, `resist_pen_pct`, `crit_damage_pct`, `linh_luc_pct`, `cast_ward_duration_pct`, `art_speed_pct`

## Build directions

1. **Sovereign Signature Arts.** Stack art-only damage multipliers and resistance penetration to turn heavy signature arts into fight-ending blows.
2. **Aftershock Discharge.** Trigger secondary free shockwave hits (`Miraculous Aftershock`, `Twin-Echo Heavenly Discharge`) whenever you cast an art.
3. **Cast-Ward Protection.** Generate ward shields on cast while transmuting damage to the foe's weakest elemental resistance.

## Facets

### 1. Đại Lực (Grand Artistry)
- **Small:** `attack_pct` +1.5 · `element_affinity_pct` +1.5
- **Stat notables:** Oai Lực (Grand Might): `attack_pct` +2.5 · Ngũ Hành Tinh Thông (Elemental Mastery): `element_affinity_pct` +2.5 · Chưởng Pháp (Grand Palm): `attack_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Grand Artistry Seal (Đại Thần Thông Ấn).** Your arts deal +18% more damage.
  - Minor: Charged Release (Tụ Lực Xuất Chiêu). +10% attack.
  - Minor: Pure Affinity (Linh Tính Thuần Khiết). +10% element affinity.

### 2. Dư Ba (Aftershock Discharge)
- **Small:** `pierce_pct` +1.5 · `crit_damage_pct` +2.0
- **Stat notables:** Chấn Động (Shockwave): `pierce_pct` +2.5 · Dư Âm Bạo Liệt (Explosive Echo): `crit_damage_pct` +3.0 · Lan Tỏa (Ripple Force): `attack_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Miraculous Aftershock (Thần Thông Dư Chấn).** When you fire an art, unleash a secondary aftershock hit (c_trig 0.35, once per 3 s).
  - Minor: Concussive Wave (Sóng Xung Kích). +8% pierce.
  - Minor: Lingering Force (Dư Lực Kéo Dài). +12% crit damage.

### 3. Linh Ấn (Spirit Seal)
- **Small:** `cast_ward_duration_pct` +2.0 · `linh_luc_pct` +2.0
- **Stat notables:** Tráo Ấn (Seal Ward): `cast_ward_duration_pct` +3.0 · Khí Tích Ấn (Seal Reserve): `linh_luc_pct` +3.0 · Hộ Ấn (Guarded Cast): `cast_ward_duration_pct` +2.0, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Cast-Ward Bastion (Linh Ấn Hộ Thân).** When you fire an art, gain a 4% max-health ward shield for 3 s (once per 4 s).
  - Minor: Extended Cast Ward (Kéo Dài Hộ Tráo). +15% cast ward duration.
  - Minor: Deep Qi Reserve (Đế Khí Thần Thông). +10% max linh lực.

### 4. Biến Hóa (Transmutation)
- **Small:** `resist_pen_pct` +1.5 · `element_affinity_pct` +1.5
- **Stat notables:** Xuyên Kháng (Resistance Breach): `resist_pen_pct` +2.5 · Chuyển Tính (Phase Shift): `element_affinity_pct` +2.5 · Phá Trận Ấn (Ward Breaker): `resist_pen_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Prismatic Penetration (Ngũ Khí Phá Kháng).** +14% resistance penetration and +10% ward bypass.
  - Minor: Fluid Aspect (Linh Biến). +10% resistance penetration.
  - Minor: Law Comprehension (Thông Ngộ Pháp Tắc). +8% technique mastery gain.

### 5. Thiên Uy (Heavenly Might)
- **Small:** `art_speed_pct` +1.5 · `crit_damage_pct` +2.0
- **Stat notables:** Uy Áp (Overbearing Might): `attack_pct` +2.5 · Thiên Phạt (Heavenly Strike): `crit_damage_pct` +3.0 · Nhanh Nhẹn Xuất Ấn (Swift Seal): `art_speed_pct` +2.0, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Heavenly Might Shock (Thiên Uy Áp Đảo).** Your arts apply 1 Pressed stack for 3 s (once per 3 s) and gain +10% art speed.
  - Minor: Quickened Seal (Thúc Ấn). +8% art speed.
  - Minor: Majestic Crit (Chí Mạng Uy Nghiêm). +12% crit damage.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Sovereign Miraculous Seal (Thần Thông Độc Tôn)** | keystone | Your arts deal +30% more damage and gain +15% resistance penetration | Arts cost +20% more linh lực | Đại Lực |
| **Twin-Echo Heavenly Discharge (Dư Ba Thần Phạt)** | keystone | Firing an art unleashes a secondary shockwave hit (c_trig 0.55, once per 3 s) | Basic hits deal 25% less damage | Dư Ba |
| **Nine-Heavens Transmutation (Cửu Tiêu Biến Hóa)** | keystone | Your damage automatically converts to the foe's least resisted element | Defense is reduced by 15% | Biến Hóa |

## Rivalries & Synergies

- **Rival:** `than_thong` (*Sovereign Miraculous Seal*) vs `van_phap` (*Myriad-Layer Mastery*) — singular supreme art vs myriad alternating methods.
- **Synergies:** Pairs naturally with `khai_khi` to offset the +20% art cost of *Sovereign Miraculous Seal*.

## World Trial

- **`ev_dao_trial_than_thong`** (`on_secret_realm` at `secret_realm`, `ruin`, `sect`): A colossal palm imprint pressed into dark-iron stone, humming with lingering shockwaves. Offers Glimpse (`than_thong`), Resonance (+1 tree point), Dao Slip (`than_thong`), or a quiet departure.
