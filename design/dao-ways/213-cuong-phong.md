# 213 · Cuồng Phong Đạo · *Cửu Tiêu Cuồng Phong* (Way of the Tempest)

> **Category:** `element` · **Gating:** `{'variants': {'phong': 30}}` · **Silhouette:** `sil_cuong_phong`
> **Road:** Cuồng Phong Lộ (`basic_speed_pct` +2.0)
> **Theme stats:** `basic_speed_pct`, `art_speed_pct`, `crit_chance_pct`, `crit_damage_pct`, `evade_pct`, `accuracy_pct`, `escape_pct`, `pierce_pct`

## Fantasy & Core Loop

Howling wind-shear crits disrupting slow heavy casts with blinding speed and gale evasion.

## Facets

### 1. Phong Nhận (Wind-Shear)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Gió Bén (Razor Gust): `crit_chance_pct` +2.5 · Lốc Xoáy Sắc (Keen Squall): `crit_damage_pct` +3.0 · Phong Thiết (Wind Cleave): `crit_chance_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Gale Shear (Cuồng Phong Xé Gió).** Your crits apply Rift for 3 s (once per 1.5 s) and deal +18% crit damage.
  - Minor: Thin Gust (Lưỡi Gió Mỏng). +4% crit chance.
  - Minor: Sharp Squall (Gió Giật Mạnh). +12% crit damage.

### 2. Cuồng Bão (Tempest Disruption)
- **Small:** `basic_speed_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Nhịp Gió Gầm (Howling Tempo): `basic_speed_pct` +2.5 · Cơn Giông Bất Ngờ (Sudden Squall): `art_speed_pct` +2.5 · Phong Tốc (Gale Speed): `basic_speed_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Eye-Wall Silence (Bão Tố Đoạn Ngâm).** When the foe fires an art, your next hit applies Silence for 1.5 s (once per 4 s).
  - Minor: Howling Wind (Tiếng Gió Rít). +10% basic speed.
  - Minor: Squall Surge (Bão Cuốn). +10% art speed.

### 3. Nhẹ Gió (Gale Step)
- **Small:** `evade_pct` +1.5 · `escape_pct` +1.5
- **Stat notables:** Nương Gió (Wind-Borne): `evade_pct` +2.5 · Thoát Thân Như Gió (Gale Escape): `escape_pct` +2.5 · Lướt Gió (Wind Glide): `evade_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Ride the Whirlwind (Ngự Phong Bất Định).** At fight start gain +20% opening haste; evading grants +10% crit chance for 3 s.
  - Minor: Wind Wing (Cánh Gió). +6% evade.
  - Minor: Swift Gale (Thuận Phong Hành). +10% travel speed.

### 4. Xuyên Vân (Cloud-Splitting)
- **Small:** `pierce_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Trời Quang (Clear Sky): `accuracy_pct` +2.5 · Lưỡi Gió Xuyên Mây (Wind-Blade): `pierce_pct` +2.5 · Nhắm Theo Gió (Wind-Guided): `accuracy_pct` +1.5, `crit_damage_pct` +1.5
- **Effects:**
  - **Major: Jetstream Pierce (Luồng Khí Xuyên Mây).** Gain +15% pierce and +12% accuracy.
  - Minor: Storm Eye (Mắt Bão). +10% accuracy.
  - Minor: Cloud Tear (Xé Mây). +10% pierce.

### 5. Hồi Phong (Cyclonic Return)
- **Small:** `basic_speed_pct` +1.5 · `evade_pct` +1.0
- **Stat notables:** Gió Thuận (Tailwind): `basic_speed_pct` +2.5 · Xoáy Tròn (Vortex Turn): `evade_pct` +2.0 · Gió Hồi (Draft Return): `art_speed_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Cyclone Echo (Vòng Xoáy Hồi Phong).** Every 5th hit triggers a wind-shear micro-hit (c_trig 0.35).
  - Minor: Gale Tailwind (Sức Gió Đẩy). +8% basic speed.
  - Minor: Draft Recovery (Hút Gió Hồi Khí). Your crits restore 1.5% max linh lực (once per 1.2 s).

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Nine-Heavens Wind-Shear (Cửu Tiêu Phong Nhận)** | keystone | Against Rift foes, your crits deal +25% crit damage. | Your max health is reduced by 12% | Phong Nhận |
| **Stormfront Rupture (Bão Tố Phá Pháp)** | keystone | When you apply Silence or hit a Silenced foe, strip 1 buff (once per 3 s). | Your defense and block rating are reduced by 20% | Cuồng Bão |
| **Untouchable Sky-Gale (Vô Ảnh Cuồng Phong)** | keystone | After evading an attack, your next hit is a guaranteed crit (once per 2.5 s). | Cannot gain shields from arts or gear | Nhẹ Gió |

## Rivalries & Synergies

- **Rival:** `luyen_nguc` (*Eternal Nether Pyre*) vs `cuong_phong` (*Nine-Heavens Wind-Shear*)

## World Trial

- **`ev_dao_trial_cuong_phong`** (`on_tribulation_end` at `mountain`, `plain`, `ruin`): Hẻm núi gió gào cắt nát đá tảng. Offers Glimpse (`cuong_phong`), Resonance (+1 tree point), Dao Slip (`cuong_phong`), or a quiet departure.
