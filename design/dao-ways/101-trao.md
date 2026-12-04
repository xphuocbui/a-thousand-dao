# 101 · Trảo Đạo · *Huyết Ưng Liệt Trảo* (Way of the Talon)

- **Category:** `arms` · **Gating:** Open (`req: {}`)
- **Road:** Huyết Trảo Lộ (`attack_pct` bleed +2.0)
- **Theme stats:** `attack_pct`, `stack_effect_pct`, `healing_pct`, `crit_chance_pct`, `crit_damage_pct`, `basic_speed_pct`, `pierce_pct`, `stack_duration_pct`

## Fantasy
Tear through wards and armor with crimson talons—stacking `bleed` lacerations, stripping defensive blessings on crit, and accelerating into a savage frenzy once prey drops below half health.

## Core Loop
1. Open fast (`First-Blood Talons`) and stack `bleed` via weapon hits and crits (`Rending Talon Slash`, `Crimson Laceration`).
2. Shred ward shields and strip buffs (`Ward-Shredding Talon`) while converting `shield_broken` into 3 extra `bleed` stacks.
3. Execute wounded targets below 50% HP (`Wounded Predator`, `Hunt the Wounded`) while leeching health from `bleed` ticks.

## Facet Breakdown

### 1. Xé Giáp (Rending Claw)
- **Small:** `attack_pct` weapon +1.5 · `pierce_pct` +1.5
- **Stat notables:** Móng Vuốt Sắc (Razor Talons): weapon ×2.5 · Cào Xé Khe Hở (Tear the Seam): pierce ×2.5 · Đôi Trảo Liên Hoàn (Twin Talon Slash): basic speed +1.5, weapon +1.5
- **Major — Rending Talon Slash (Liệt Trảo Xé Thịt):** Weapon hits apply 1 `bleed` stack (once per 1.5 s) and deal +15% more damage to bleeding foes.
- **Minor — First-Blood Talons (Vuốt Nhọn Khai Phong):** For the first 6 s of combat, gain +15% basic speed and +10% crit chance.
- **Minor — Peel the Plate (Bóc Giáp Sắt):** Weapon hits against bleeding foes gain +12% pierce damage.

### 2. Huyết Ngân (Crimson Laceration)
- **Small:** `attack_pct` bleed +1.5 · `stack_effect_pct` bleed +1.5
- **Stat notables:** Vết Cào Sâu (Deep Laceration): bleed stack effect ×2.5 · Máu Chảy Không Ngớt (Unceasing Bleed): bleed duration ×2.5 · Huyết Sắc Lệ Trảo (Crimson Claw): bleed +2.0, crit damage +2.0
- **Major — Crimson Laceration (Huyết Ngân Thấu Cốt):** Your crits apply 2 `bleed` stacks, and `bleed` ticks deal +25% more damage.
- **Minor — Lingering Bleed (Chảy Máu Dài Lâu):** +15% `bleed` stack duration.
- **Minor — Blood-Scented Claw (Khát Máu Nhẹ):** Gain +1.5% life leech while the foe is bleeding.

### 3. Phá Tráo (Ward-Tearing Talon)
- **Small:** `crit_chance_pct` +1.5 · `attack_pct` weapon +1.5
- **Stat notables:** Cào Vỡ Linh Tráo (Shred the Ward): weapon ×2.5 · Xé Bỏ Gia Trì (Strip the Blessing): crit chance +2.0, pierce +1.5 · Đoạt Khí Hộ Thể (Snatch the Guard): crit damage +2.5, weapon +1.0
- **Major — Ward-Shredding Talon (Phá Tráo Đoạt Linh):** Your weapon hits sweep all ward shields and strip 1 buff on crit (once per 2 s).
- **Minor — Hook the Ward Seam (Móc Vào Khe Tráo):** Deal +18% more damage while the foe has a shield up.
- **Minor — Tear the Barrier (Xé Rách Hộ Thuẫn):** Breaking a shield applies 3 `bleed` stacks.

### 4. Săn Mồi (Predator's Scent)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +2.0
- **Stat notables:** Ngửi Mùi Máu (Scent of Blood): crit chance ×2.0 · Hút Huyết Sinh Lực (Predator's Leech): healing ×2.0 · Xé Xác Con Mồi (Savage Finish): crit damage ×3.0
- **Major — Wounded Predator (Huyết Địch Bội Lực):** Deal +28% more damage against foes below 50% health, and leech +3% health on ticks.
- **Minor — Hunt the Wounded (Truy Đuổi Kẻ Thương):** Gain +15% basic speed when the foe is below 50% health.
- **Minor — Predator's Spoils (Thu Hoạch Chiến Lợi):** +10% hunting yield in wild beast encounters.

### 5. Ưng Kích (Diving Strike)
- **Small:** `basic_speed_pct` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Lao Xuống Như Ưng (Hawk Dive): basic speed ×2.5 · Móng Chụp Chí Mạng (Fatal Grasp): crit chance ×2.5 · Nhanh Như Chớp (Talon Flash): basic speed +1.5, crit chance +1.5
- **Major — Diving Hawk Rend (Huyết Ưng Phác Thực):** Every 4th basic hit triggers a diving talon strike (65% power) that applies 2 `bleed` stacks.
- **Minor — Wind-Skimming Wings (Đôi Cánh Lướt Gió):** +10% basic speed.
- **Minor — Snap Finish (Đoạt Mệnh Tức Khắc):** +15% crit damage against bleeding foes.

## Capstones
| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Crimson Talon Frenzy (Huyết Trảo Cuồng Liệt)** | keystone | Crits apply 2 `bleed`, `bleed` deals +30% more damage, +4% life leech vs bleeding | -20% ward power | Huyết Ngân |
| **Ward-Shredding Raze (Phá Tráo Toái Thuẫn)** | keystone | Sweep all ward shields and strip 1 buff on crit (once per 1.5 s) | -15 block rating | Phá Tráo |
| **Apex Predator's Rend (Ưng Kích Đoạt Mệnh)** | keystone | Deal +40% more damage against foes below 50% health | -20% all resistances | Săn Mồi |

## Rivalries & Synergies
- **Rival:** `Apex Predator's Rend` vs `Immovable Iron Citadel` (`thuan_bash`).
- **Tags:** `Crimson Talon Frenzy` requires `bleed`.

## World Trial (`ev_dao_trial_trao`)
- **Hook:** `on_discover` (`beast_lair`, `forest`, `ruin`) — *Năm vết cào xé rách vách đá thạch anh* (Five Talon Gashes Across Quartz Stone).
- **Choices:** Glimpse `trao`, gain 1 tree point, scribe a `dao_slip`, or withdraw quietly.
