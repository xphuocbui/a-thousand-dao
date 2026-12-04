# 110 · Lưu Ly Đạo · *Lưu Ly Tịnh Thân* (Way of Glazed Crystal)

> **Category:** `defense` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_luu_ly`
> **Road:** Lưu Ly Lộ (`soul_res_pct` +2.0)
> **Theme stats:** `soul_res_pct`, `status_resist_pct`, `resist_pct`, `defense_pct`, `tam_ma_resist_pct`, `ward_efficiency_pct`, `healing_pct`, `body_shield_pct`

## Build directions

1. **Crystal Purification.** Periodically cleanse debuffs and heal 2.5% max health per cleanse, stacking resistances after each purification.
2. **Prismatic Refraction.** Blind attackers when they apply statuses and reflect curses and soul damage back onto casters.
3. **Untainted Soul-Body.** Use body shields to stop soul hits and maintain high soul and heart-demon resistance.

## Facets

### 1. Lưu Ly Thân (Glazed Crystal Body)
- **Small:** `defense_pct` +1.5 · `body_shield_pct` +1.5
- **Stat notables:** Thân Trong Suốt (Translucent Frame): `defense_pct` +2.5 · Giáp Pha Lê (Crystal Mantle): `body_shield_pct` +2.5 · Ánh Men Sứ (Glazed Sheen): `defense_pct` +1.5, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Glazed Crystal Armor (Lưu Ly Bảo Giáp).** Your body shield also absorbs 25% of incoming soul and chaos damage; when hit, gain a 3% max-health shield (once per 4 s).
  - Minor: Polished Facet (Mặt Kính Sáng). +10% defense.
  - Minor: Thick Glaze (Lớp Men Dày). +10% body shield.

### 2. Tịnh Khiết (Spotless Purity)
- **Small:** `status_resist_pct` +1.5 · `healing_pct` +1.5
- **Stat notables:** Không Nhiễm Bụi (Unstained): `status_resist_pct` +2.5 · Rửa Sạch (Purifying Wash): `healing_pct` +2.5 · Tâm Như Ngọc (Jade-Clear Heart): `status_resist_pct` +1.5, `tam_ma_resist_pct` +1.5
- **Effects:**
  - **Major: Crystal Purification (Lưu Ly Tịnh Hóa).** Every 5 s, cleanse 1 debuff or curse from yourself; each cleanse heals you for 2.5% of max health.
  - Minor: Crystal Clear (Trong Veo). +10% status resistance.
  - Minor: Crystal Dust Wash (Tẩy Trần). +10% healing.

### 3. Chiết Quang (Light Refraction)
- **Small:** `resist_pct` +1.5 · `ward_efficiency_pct` +1.5
- **Stat notables:** Lăng Kính (Crystal Prism): `resist_pct` +2.5 · Tán Xạ Ánh Sáng (Refracting Shield): `ward_efficiency_pct` +2.5 · Phản Chiếu (Mirror Glaze): `resist_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Prismatic Refraction (Thất Sắc Chiết Quang).** Whenever an enemy applies a curse or debuff to you, apply Blinded for 2 s to the attacker (once per 3 s).
  - Minor: Bright Bevel (Mặt Cắt Sáng). +10% all resistances.
  - Minor: Dazzling Glaze (Chói Mắt). +10% ward efficiency.

### 4. Hộ Hồn (Soul Purity)
- **Small:** `soul_res_pct` +1.5 · `tam_ma_resist_pct` +1.5
- **Stat notables:** Thần Thức Trong Suốt (Clear Spirit): `soul_res_pct` +2.5 · Trừ Tâm Ma (Clear Heart Demon): `tam_ma_resist_pct` +2.5 · Hồn Kính (Mirror Soul): `soul_res_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Crystal Soul-Ward (Lưu Ly Hộ Hồn Tráo).** When you take soul damage, reduce it by 20% and reflect 20% of the soul damage back to the attacker.
  - Minor: Crystal Steady Soul (Định Hồn). +10% soul resistance.
  - Minor: Crystal Untainted Mind (Tâm Không Vẩn Đục). +12% heart demon resistance.

### 5. Ngọc Luyện (Kiln-Fired Temper)
- **Small:** `defense_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Lửa Lò Luyện (Kiln Fire): `resist_pct` +2.5 · Men Ngọc (Porcelain Sheen): `defense_pct` +2.5 · Trong Ngoài Như Một (Pure Inside and Out): `soul_res_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Kiln-Tempered Radiance (Bát Nhã Lưu Ly Quang).** Every time you cleanse a debuff, gain +12% all resistances and +12% soul resistance for 5 s.
  - Minor: Flawless Glaze (Không Tì Vết). +8% defense.
  - Minor: Tempered Spirit (Luyện Tâm). Heart demon gain after fights is reduced by 15%.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Spotless Glazed Crystal Body (Vô Cấu Lưu Ly Thân)** | keystone | While above 50% health, incoming tick damage is blocked by 50% and Crystal Purification triggers every 3 s | Your ward shields have 20% less maximum capacity | Tịnh Khiết |
| **Untainted Crystal Soul-Body (Lưu Ly Kim Thân Bất Nhiễm)** | keystone | Gain +40% soul resistance and reflect 35% of curse applications back onto the attacker | You deal 15% less physical damage | Hộ Hồn |
| **Nine-Color Crystal Dome (Cửu Sắc Lưu Ly Tráo)** | keystone | When your ward absorbs damage, gain 1 Water buff stack (once per 2 s) and cleanse 1 debuff (once per 6 s) | Your basic attack speed is reduced by 15% | Chiết Quang |

## Rivalries & Synergies

- **Rival:** `quy_shell` (*Eight-Trigram Tortoise Carapace*) vs `luu_ly` (*Spotless Glazed Crystal Body*).
- **Synergies:** Premier counter to soul-attackers, curse-casters, and heart-demon attrition.

## World Trial

- **`ev_dao_trial_luu_ly`** (`on_tribulation_end` at `mountain`, `sect`, `ruin`): A spotless translucent crystal pagoda refracting sunlight into seven pure hues amidst scorched ash. Offers Glimpse (`luu_ly`), Resonance (+1 tree point), Dao Slip (`luu_ly`), or a quiet departure.
