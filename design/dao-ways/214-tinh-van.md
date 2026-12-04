# 214 · Tinh Vân Đạo · *Ngân Hà Tinh Vân* (Way of Stardust)

> **Category:** `element` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_tinh_van`
> **Road:** Tinh Vân Lộ (`linh_luc_regen_pct` +2.0)
> **Theme stats:** `linh_luc_regen_pct`, `health_regen_pct`, `evade_pct`, `status_resist_pct`, `art_speed_pct`, `cultivation_speed_pct`, `dao_tam`, `co_duyen_pct`

## Fantasy & Core Loop

Luminous astral shimmer scattering micro-hits, serene regeneration, and starlight poise.

## Facets

### 1. Tinh Quang (Starlight Shimmer)
- **Small:** `evade_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Màn Tinh Vân (Nebula Veil): `evade_pct` +2.0 · Nhịp Ánh Sao (Starlight Cadence): `art_speed_pct` +2.5 · Lấp Lánh (Star Glint): `evade_pct` +1.5, `linh_luc_regen_pct` +1.5
- **Effects:**
  - **Major: Astral Scatter (Tinh Quang Tán Ảnh).** When you evade an attack, scatter a starlight micro-hit (c_trig 0.28, once per 1.2 s).
  - Minor: Starry Mist (Sương Sao Mờ). +6% evade.
  - Minor: Starlight Pace (Ánh Sao Nhẹ). +8% art speed.

### 2. Ngân Hà (Serene Milky Way)
- **Small:** `linh_luc_regen_pct` +1.5 · `health_regen_pct` +1.5
- **Stat notables:** Sương Sao Dưỡng Thân (Dew of Stars): `health_regen_pct` +2.5 · Mạch Ngân Hà (Astral Wellspring): `linh_luc_regen_pct` +2.5 · Tĩnh Thủy Tinh Hà (Starry River): `health_regen_pct` +1.5, `linh_luc_regen_pct` +1.5
- **Effects:**
  - **Major: Stardust Tide (Ngân Hà Dưỡng Tĩnh).** +15% HP regen and +15% linh lực regen; every 4 s cleanse 1 debuff while above 50% linh lực.
  - Minor: Morning Star Dew (Giọt Sao Mai). +10% HP regen.
  - Minor: Star Spring (Suối Tinh Tú). +10% linh lực regen.

### 3. Tinh Trần (Stardust Motes)
- **Small:** `status_resist_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Tâm Tĩnh Như Sao (Serene Mind): `status_resist_pct` +2.5 · Đạo Tâm Tinh Tú (Astral Poise): `dao_tam` +2.5 · Ngắm Sao Tĩnh Tu (Star-Gazing): `cultivation_speed_pct` +2.0
- **Effects:**
  - **Major: Luminous Dust (Tinh Trần Tụ Hội).** Each art fired grants 1 Stardust stack (cap 5); at 5 stacks, consume to heal 6% max HP and gain a 6% max HP shield.
  - Minor: Quiet Dust (Bụi Sao Tĩnh Lặng). +10% status resist.
  - Minor: Astral Meditation (Quán Tinh Tu Luyện). +4% cultivation speed.

### 4. Huyền Tinh (Astral Mirage)
- **Small:** `evade_pct` +1.5 · `co_duyen_pct` +1.5
- **Stat notables:** Sao Định Mệnh (Fated Star): `co_duyen_pct` +2.5 · Bước Ánh Sao (Shimmering Step): `evade_pct` +2.0 · Ảo Ảnh Tinh Tú (Mirage Poise): `status_resist_pct` +1.5, `co_duyen_pct` +1.5
- **Effects:**
  - **Major: Star-Veil Mirage (Huyễn Tinh Hóa Ảnh).** At fight start summon 1 decoy; evading restores 2% max HP (once per 2 s).
  - Minor: Starlit Fortune (Duyên Tinh Tú). +8% cơ duyên.
  - Minor: Nebula Dodge (Ánh Mờ Né Đòn). +6% evade.

### 5. Tinh Vân Hội (Nebula Convergence)
- **Small:** `art_speed_pct` +1.5 · `linh_luc_regen_pct` +1.5
- **Stat notables:** Quỹ Đạo Tĩnh (Quiet Orbit): `art_speed_pct` +2.5 · Tinh Lực Dồi Dào (Starry Reserve): `linh_luc_regen_pct` +2.5 · Hội Tụ Ánh Sao (Star Convergence): `art_speed_pct` +1.5, `health_regen_pct` +1.5
- **Effects:**
  - **Major: Nebula Resonance (Tinh Vân Cộng Hưởng).** Every 3rd art fires an extra astral mote (c_trig 0.35) and restores 3% max linh lực.
  - Minor: Orbit Cadence (Vòng Xoay Sao). +8% art speed.
  - Minor: Star-Blessed (Phúc Tinh Dưỡng Mạch). +10% healing.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Meteor-Shower Shimmer (Mưa Sao Băng Lấp Lánh)** | keystone | Your astral micro-hits apply Blinded for 1.5 s (once per 2.5 s) and deal +20% damage. | Your physical basic attack damage is reduced by 15% | Tinh Quang |
| **Immortal Nebula Sanctuary (Bất Tử Tinh Hà Điện)** | keystone | While above 70% HP, gain +25% HP regen, +25% linh lực regen, and +15% status resist. | Your crit damage is reduced by 15% | Ngân Hà |
| **Cosmic Dust Convergence (Vũ Trụ Tinh Trần Hội)** | keystone | Consuming 5 Stardust stacks also triggers 2 rapid astral micro-hits (c_trig 0.30 each). | Your max shield cannot exceed 25% of max HP | Tinh Trần |

## Rivalries & Synergies

- **Rival:** `chuong_khi` (*Endless Bog Miasma*) vs `tinh_van` (*Immortal Nebula Sanctuary*)

## World Trial

- **`ev_dao_trial_tinh_van`** (`on_breakthrough` at `mountain`, `sect`, `shrine`): Dải tinh vân lấp lánh trên bầu trời đêm thanh tĩnh. Offers Glimpse (`tinh_van`), Resonance (+1 tree point), Dao Slip (`tinh_van`), or a quiet departure.
