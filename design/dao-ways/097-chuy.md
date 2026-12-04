# 097 · Chùy Đạo · *Chấn Nhạc Trọng Chùy* (Way of the War Mace)

- **Category:** `arms` · **Gating:** Open (`req: {}`)
- **Road:** Chấn Nhạc Lộ (`resist_pen_pct` physical +2.0)
- **Theme stats:** `attack_pct`, `resist_pen_pct`, `status_duration_pct`, `artifact_attack_pct`, `defense_pct`, `khi_huyet_pct`, `block_rating`, `status_resist_pct`

## Fantasy
Deliver concussive blunt shockwaves that rattle armor from the inside out—stacking `weighed` and `paralytic` while bypassing physical defenses with internal tremor force.

## Core Loop
1. Land every 3rd weapon hit (`Concussive Shockwave`) to emit a blunt shockwave and apply `weighed`.
2. Chain `Limb-Numbing Tremor` onto `weighed` targets to inflict `paralytic`, raising accuracy and art speed.
3. Build `Echo` (`chuy_echo`, cap 3) on status applications and detonate them with `Triple Aftershock`, backed by `Bone-Bypassing Force`.

## Facet Breakdown

### 1. Chấn Nhạc (Concussive Shock)
- **Small:** `attack_pct` physical +1.5 · `resist_pen_pct` physical +1.5
- **Stat notables:** Chùy Chấn (Mace Shock): physical ×2.5 · Thấu Giáp Chấn (Penetrating Jolt): physical pen ×2.5 · Âm Vang Nặng (Heavy Resonance): weapon +1.5, status duration +1.5
- **Major — Concussive Shockwave (Chấn Nhạc Kinh Thiên):** Every 3rd weapon hit emits a concussive shockwave (60% power) and applies `weighed` for 4 s.
- **Minor — Ringing Blow (Đập Vang):** Weapon hits deal +12% more damage to `weighed` foes.
- **Minor — Deep Concussion (Lực Nện Sâu):** +10% status duration on your physical hits.

### 2. Trầm Trọng (Crushing Weight)
- **Small:** `khi_huyet_pct` +1.0 · `defense_pct` +1.5
- **Stat notables:** Thân Như Bàn Thạch (Stone-Like Body): defense ×2.5 · Sức Nặng Ngàn Cân (Thousand-Catty Might): health ×1.5 · Vững Thế Chùy (Anchored Mace): block rating +2.0, status resist +1.5
- **Major — Thousand-Catty Mace (Thiên Quân Trọng Chùy):** While above 60% health, gain +20% more damage and +15% status resist.
- **Minor — Mace Braced Stance (Chống Đẩy Lùi):** Take 8% less damage from incoming hits.
- **Minor — Sinew and Bone Tempering (Rèn Luyện Gân Cốt):** +8% body-tempering cultivation efficiency.

### 3. Tê Liệt (Paralytic Tremor)
- **Small:** `status_duration_pct` +1.5 · `attack_pct` weapon +1.5
- **Stat notables:** Tê Dại Kinh Mạch (Numbed Meridians): status duration ×2.5 · Đánh Tê Tay (Arm-Numbing Smash): weapon +2.0, physical pen +1.0 · Chậm Nhịp Địch (Slowed Cadence): status duration +1.5, defense +1.5
- **Major — Limb-Numbing Tremor (Chấn Tê Tứ Chi):** Weapon hits against `weighed` foes apply `paralytic` for 3 s (once per 3 s), and deal +16% more damage to `paralytic` foes.
- **Minor — Slowed Cadence (Chậm Nhịp Địch):** +15% accuracy against `paralytic` foes.
- **Minor — Hammering Follow-Up (Búa Đập Liên Hồi):** Gain +10% art speed for 3 s after applying `paralytic`.

### 4. Thấu Cốt (Armor-Bypassing Quake)
- **Small:** `resist_pen_pct` physical +2.0 · `artifact_attack_pct` weapon +1.5
- **Stat notables:** Cách Sơn Đả Ngưu (Through-Armor Strike): physical pen ×3.0 · Chùy Đầu Nạm Sắt (Iron-Studded Head): weapon artifact attack ×2.5 · Xuyên Thấu Nội Phủ (Internal Quake): physical pen +1.5, physical +1.5
- **Major — Bone-Bypassing Force (Thấu Cốt Ám Kình):** Your physical hits bypass 22% of enemy defenses and gain +15% physical penetration.
- **Minor — Crush the Shell (Đập Vỡ Hộ Thể):** Deal +15% more damage while the foe has a shield.
- **Minor — Ore and Stone Assay (Tinh Luyện Kim Thạch):** +8% refining quality chance on heavy metal gear.

### 5. Dư Chấn (Aftershock Echo)
- **Small:** `block_rating` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Vang Vọng Không Dứt (Lingering Echo): status duration ×2.0 · Chùy Chặn Đòn (Mace Ward-Off): block rating ×2.5 · Tâm Không Động (Unshaken Core): status resist ×2.5
- **Major — Triple Aftershock (Dư Chấn Tam Điệp):** Applying `weighed` or `paralytic` stores 1 Echo (cap 3); your next art consumes all Echoes for +12% more damage per stack.
- **Minor — Resonant Guard (Hồi Âm Hộ Thân):** Gain +10 block rating while you hold any Echo stack.
- **Minor — Steady the Mind (Chấn Định Tâm Thần):** +10% timer resist against foe slowdowns.

## Capstones
| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Earth-Shaking Tremor (Địa Động Sơn Dao)** | keystone | Every 3rd weapon hit applies `weighed` and `paralytic` and deals +30% more damage | -20% basic speed | Chấn Nhạc |
| **Bone-Bypassing Impact (Cách Sơn Đả Ngưu)** | keystone | +35% damage bypass and +20% physical penetration on physical hits | You cannot gain qi on hit | Thấu Cốt |
| **Thunderous Nerve-Jolt (Lôi Chấn Tê Mạch)** | keystone | Applying `paralytic` triggers a blunt tremor hit (55% power, once per 1.2 s) | -20% evade | Tê Liệt |

## Rivalries & Synergies
- **Rival:** `Earth-Shaking Tremor` vs `Whirlwind Staff Cadence` (`con`).
- **Synergies:** Excels against high-defense `thuan_bash` tanks via `bypass` and `weighed`.

## World Trial (`ev_dao_trial_chuy`)
- **Hook:** `on_fight_end` (`ruin`, `mountain`, `beast_lair`) — *Chuông đá trầm âm giữa dư chấn chiến trường* (The Deep-Ringing Bronze Bell Amidst Aftershocks).
- **Choices:** Glimpse `chuy`, gain 1 tree point, scribe a `dao_slip`, or cover the bell and depart.
