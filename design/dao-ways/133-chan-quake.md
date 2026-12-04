# 133 · Chấn Đạo · *Địa Mạch Kinh Lôi* (Way of Tectonic Shock)

> **Category:** `element` · **Gating:** `elements.tho >= 30` · **Silhouette:** `sil_chan_quake`
> **Road:** Địa Chấn Lộ (`attack_pct` +2.0)
> **Theme stats:** `attack_pct`, `pierce_pct`, `khi_huyet_pct`, `defense_pct`, `block_rating`, `crit_damage_pct`, `resist_pen_pct`, `status_duration_pct`

## Build directions

1. **Fault-Line Tremors.** Continuously inflict Off-Guard and Pressed via Seismic Pulse and Continental Rift to open enemy defenses.
2. **Stance Shatter.** Punish Off-Guard and Pressed targets with Shatter Ground Stance and Shattered Mountain Pillar (+30% damage, ignore block).
3. **Unmovable Aftershock.** Anchor in place with Unmovable Bedrock while triggering free Aftershock Slam hits on crits and arts.

## Facets

### 1. Địa Mạch (Fault-Line Pulse)
- **Small:** `attack_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Đứt Gãy Sâu (Deep Fault): `attack_pct` +2.5 · Lưỡi Đá Xẻ Núi (Rock Cleaver): `pierce_pct` +2.5 · Chấn Mạch Xung Kích (Fault Surge): `attack_pct` +1.5, `crit_damage_pct` +1.5
- **Effects:**
  - **Major: Seismic Pulse (Địa Mạch Chấn Động).** Every 4 s, emit a ground tremor that applies 1 Off-Guard stack to the foe for 3 s.
  - Minor: Deep Faultline (Khe Nứt Địa Tầng). +10% attack.
  - Minor: Stone Splitter (Phá Thạch Kích). +8% pierce.

### 2. Áp Bách (Crushing Pressure)
- **Small:** `defense_pct` +1.5 · `status_duration_pct` +1.0
- **Stat notables:** Trọng Lực Trấn Áp (Gravity Surge): `status_duration_pct` +2.5 · Thế Đá Huyền Vũ (Basalt Stance): `defense_pct` +2.5 · Sơn Áp Trầm Trọng (Mountain Weight): `defense_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Tectonic Pressure (Địa Áp Trầm Trọng).** Your crits and art hits apply 1 Pressed stack for 3 s (once per 2 s).
  - Minor: Lasting Gravity (Trọng Lực Kéo Dài). +10% status duration.
  - Minor: Basalt Hide (Thân Đá Cứng Rắn). +10% defense.

### 3. Toái Thạch (Stance Shatter)
- **Small:** `crit_damage_pct` +1.5 · `resist_pen_pct` +1.0
- **Stat notables:** Nứt Tầng Đá Gốc (Cracked Bedrock): `crit_damage_pct` +2.5 · Xuyên Kháng Địa Chấn (Seismic Penetration): `resist_pen_pct` +2.5 · Phá Thế Lập Địa (Stance Breaker): `crit_damage_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Shatter Ground Stance (Toái Thạch Phá Thế).** Hits against Off-Guard or Pressed foes deal +18% more damage and gain +25% ward bypass.
  - Minor: Shattered Stone (Đá Vỡ Sắc Bén). +12% critical damage.
  - Minor: Tremor Penetration (Chấn Xuyên Thấu). +10% resistance penetration.

### 4. Sơn Băng (Mountain Collapse)
- **Small:** `khi_huyet_pct` +1.5 · `block_rating` +1.0
- **Stat notables:** Khối Núi Vững Chắc (Mountain Mass): `khi_huyet_pct` +2.5 · Khiên Đá Bất Động (Bedrock Shield): `block_rating` +2.5 · Thế Núi Không Lay (Unshaken Peak): `block_rating` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Unmovable Bedrock (Bàn Thạch Bất Di).** While above 50% health, gain +15% block rating and immunity to knockback/displacement.
  - Minor: Mountain Bulk (Thân Như Thái Sơn). +10% max health.
  - Minor: Quarry Sense (Mạch Khoáng Địa Tầng). During refining, sense earth-vein ores (+10% refining success).

### 5. Dư Chấn (Aftershock)
- **Small:** `attack_pct` +1.5 · `defense_pct` +1.0
- **Stat notables:** Vòng Sóng Dư Chấn (Tremor Ring): `attack_pct` +2.5 · Thiết Căn Bám Đất (Iron-Rooted): `block_rating` +2.5 · Chấn Kình Phản Kích (Seismic Counter): `defense_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Aftershock Slam (Dư Chấn Đập Đất).** When you land a crit or break a shield, trigger a free seismic hit and apply 1 Pressed stack (once per 2.5 s).
  - Minor: Shock Ring (Sóng Rung Chấn). +8% basic attack power.
  - Minor: Rooted Stance (Chân Đứng Bất Di). +10% block rating.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Continental Rift (Đại Địa Liệt Ngân)** | keystone | Seismic Pulse fires every 2.5 s, applying both Off-Guard and Pressed and dealing a free seismic hit | Your evade rating is reduced by 15% | Địa Mạch |
| **Shattered Mountain Pillar (Bất Chu Sơn Băng)** | keystone | Foes afflicted with both Off-Guard and Pressed take +30% more damage and your hits ignore block | Basic attack speed is reduced by 12% | Toái Thạch |
| **Endless Aftershock (Dư Chấn Bất Tuyệt)** | keystone | Every art you fire triggers an Aftershock Slam free hit and applies 1 Sundered stack | Art qi cost is increased by 15% | Dư Chấn |

## Rivalries & Synergies

- **Rival:** `chan_quake` (*Shattered Mountain Pillar*) vs `thanh_am` (*Heaven-Bell Shatters Defense*) — earth-shattering force vs block-ignoring sonic waves.
- **Synergies:** Pairs with earth/force arts and heavy bruisers who punish static targets.

## World Trial

- **`ev_dao_trial_chan_quake`** (`on_fight_end` at `mountain`, `ruin`, `wild`): A straight fault-line fissure splitting the earth after combat, thrumming with rhythmic underground pulses. Offers Glimpse (`chan_quake`), Resonance (+1 tree point), Dao Slip (`chan_quake`), or a quiet departure.
