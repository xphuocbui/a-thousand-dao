# 148 · Chiêm Bốc Đạo · *Lục Hào Tiên Tri* (Way of Hexagrams & Omens)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_chiem_omen`
> **Road:** Bốc Quái Lộ (`evade_pct` +2.0)
> **Theme stats:** `evade_pct`, `crit_chance_pct`, `accuracy_pct`, `co_duyen_pct`, `khi_van`, `status_resist_pct`, `art_speed_pct`, `dao_tam`

## Build directions

1. **Auspicious Omen Crit.** Accumulate Omen stacks every 4–5 pulses and consume them on key arts for guaranteed critical strikes and +25% critical damage.
2. **Ill-Omen Evasion.** Dodge incoming strikes to inflict Afraid and Off-Guard on the foe while gaining art speed and linh lực.
3. **Bane-to-Boon Reversal.** Turn incoming critical hits and debuffs into +20% evade and +15% all resistances.

## Facets

### 1. Cát Quái (Auspicious Hexagram)
- **Small:** `crit_chance_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Thượng Cát (High Auspice): `crit_chance_pct` +2.5 · Quẻ Lành (Fair Omen): `accuracy_pct` +2.5 · Hào Động (Stirring Line): `art_speed_pct` +2.0, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Auspicious Timing (Cát Triệu Đắc Thời).** Every 4 pulses, gain 1 Omen stack (cap 3); your next art consumes 1 stack for +25% critical chance and +15% critical damage.
  - Minor: Read the Line (Đọc Hào). +6% critical chance.
  - Minor: With the Omen (Thuận Thế). +10% accuracy.

### 2. Hung Quái (Inauspicious Omen)
- **Small:** `accuracy_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Cảnh Báo (Ill Warning): `art_speed_pct` +2.5 · Phá Khí (Break Luck): `accuracy_pct` +2.5 · Quẻ Hung (Dark Hexagram): `crit_chance_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Ill Omen Weighs the Foe (Hung Triệu Áp Địch).** Your arts have a 35% chance to inflict Afraid for 2 s (once per 4 s).
  - Minor: Grim Forecast (Lời Tiên Tri Xấu). Your critical strikes apply 1 Off-Guard stack for 1 s (once per 4 s).
  - Minor: Counter-Hexagram (Quẻ Nghịch). +8% art speed.

### 3. Tiên Tri (Foresight)
- **Small:** `evade_pct` +1.5 · `co_duyen_pct` +1.5
- **Stat notables:** Biết Trước (Foreknown Blow): `evade_pct` +2.5 · Cơ Duyên (Fated Chance): `co_duyen_pct` +2.5 · Lách Họa (Sidestep Calamity): `evade_pct` +2.0, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Foresight Evades Harm (Tiên Tri Tỵ Hung).** At fight start, gain +14% evade for 6 s; whenever you evade, gain +8% art speed for 3 s (once per 2 s).
  - Minor: Dodge the Omen (Tránh Sát). +6% evade.
  - Minor: Half-Beat Ahead (Bước Trước Một Nhịp). When you evade, restore 2% max linh lực (once per 2 s).

### 4. Thiên Cơ (Celestial Pivot)
- **Small:** `khi_van` +1.5 · `dao_tam` +1.5
- **Stat notables:** Thiên Cơ (Heaven's Pivot): `khi_van` +2.5 · Tĩnh Đoán (Calm Divination): `dao_tam` +2.5 · Ứng Mệnh (Answer Fate): `status_resist_pct` +2.0, `khi_van` +1.5
- **Effects:**
  - **Major: Celestial Pivot Protection (Thiên Cơ Hộ Mệnh).** Gain +15% status resistance; once per fight, when a hit would drop you below 20% health, evade it instead.
  - Minor: Smooth Fortune (Vận Khí Hanh Thông). +10% status resistance.
  - Minor: Travel Divination (Gieo Quẻ Xuất Hành). Divining omens before travel grants +10% encounter fortune.

### 5. Chuyển Quái (Turning the Hexagram)
- **Small:** `status_resist_pct` +1.5 · `evade_pct` +1.5
- **Stat notables:** Đảo Quẻ (Invert the Hexagram): `evade_pct` +2.5 · Hóa Giải (Dissolve Ill Luck): `status_resist_pct` +2.5 · Thái Lai (Returning Peace): `dao_tam` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Invert the Hexagram (Đảo Quẻ Chuyển Vận).** When you are hit by a critical strike, gain +15% evade and +15% critical chance for 3 s (once per 4 s).
  - Minor: Turn Bane to Boon (Gặp Hung Hóa Cát). When afflicted with a debuff, restore 2% max health (once per 3 s).
  - Minor: Turn the Wheel (Xoay Càn Khôn). +10% timer resistance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Six-Line Auspicious Omen (Lục Hào Cát Triệu)** | keystone | Every 5 pulses, gain 1 Auspicious Omen; your next art consumes it for a guaranteed critical strike and +25% critical damage | Basic attacks cannot critically strike | Cát Quái |
| **Ill Omen at the Gate (Hung Triệu Lâm Môn)** | keystone | When you evade an attack, inflict Afraid and Off-Guard on the foe for 2 s (once per 4 s) | Max health is reduced by 10% | Hung Quái |
| **Extremity Turns to Harmony (Bĩ Cực Thái Lai)** | keystone | When you are hit by a critical strike or afflicted with a debuff, gain +20% evade and +15% all resistances for 3 s (once per 4 s) | Healing received is reduced by 18% | Chuyển Quái |

## Rivalries & Synergies

- **Rival:** `su_chron` (*Iron Brush of the Annals*) vs `chiem_omen` (*Six-Line Auspicious Omen*) — fate-divining omens vs recorded historical certainty.
- **Synergies:** Pairs naturally with evade-focused art builds and high-critical-damage burst techniques.

## World Trial

- **`ev_dao_trial_chiem_omen`** (`on_tribulation_end` at `mountain`, `temple`, `secret_realm`): An ancient tortoise plastron etched with six hexagram lines that cracks into a fresh omen as thunder fades. Offers Glimpse (`chiem_omen`), Resonance (+1 tree point), Dao Slip (`chiem_omen`), or a quiet departure.
