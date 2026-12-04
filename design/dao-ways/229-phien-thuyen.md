# 229 · Châu Phiệt Đạo · *Ngự Phong Độ Hải* (Way of Spirit Vessels)

> **Category:** `craft` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_phien_thuyen`
> **Road:** Ngự Phiệt Lộ (`evade_pct` +2.0)
> **Theme stats:** `travel_speed_pct`, `escape_pct`, `evade_pct`, `body_shield_pct`, `ward_efficiency_pct`, `art_speed_pct`, `resist_pct`, `khi_van`

## Build directions

1. **Wind-Sail Tempo.** Convert every evade into Wind buff stacks and +12%–15% art speed bursts.
2. **Steady-Helm Stability.** Stack knockback immunity with high status and timer resistance.
3. **Swift Ark Transit.** Accelerate world travel speed and early-combat escape/evade windows, backed by hull ward shields.

## Facets

### 1. Bàn Lái (Steady Helm)
- **Small:** `resist_pct` +1.5 · `evade_pct` +1.5
- **Stat notables:** Bánh Lái Vững (Iron Rudder): `resist_pct` +2.5 · Lách Sóng (Tiller Turn): `evade_pct` +2.5 · Định Hướng (True Bearing): `resist_pct` +1.5, `khi_van` +1.5
- **Effects:**
  - **Major: Steady-Helm Balance (Bàn Lái Định Ba).** You cannot be knocked back and gain +12% status resistance and +12% timer resistance.
  - Minor: Hold the Tiller (Giữ Lái). +10% status resistance.
  - Minor: Steady Bow (Vững Mũi). +10% timer resistance.

### 2. Phong Phàm (Wind Sail)
- **Small:** `evade_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Căng Buồm (Full Sail): `art_speed_pct` +2.5 · Đón Gió (Catch the Gust): `evade_pct` +2.5 · Cánh Buồm Bạc (Silver Sail): `evade_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Wind-Sail Surge (Phong Phàm Ngự Lãng).** When you evade, gain +12% art speed for 3 s and 1 Wind buff stack (once per 2 s).
  - Minor: Tailwind (Gió Thuận). +6% evade.
  - Minor: Trimmed Sail (Buồm Nhẹ). +8% art speed.

### 3. Thuyền Tráo (Hull Ward)
- **Small:** `body_shield_pct` +1.5 · `ward_efficiency_pct` +1.5
- **Stat notables:** Mạn Thuyền Kín (Sealed Hull): `body_shield_pct` +2.5 · Tráo Căng Gió (Wind-Woven Ward): `ward_efficiency_pct` +2.5 · Vỏ Phiệt (Ark Plating): `body_shield_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Hull-Ward Barrier (Châu Phiệt Hộ Tráo).** On fight start and every 10 s, raise a 6% max-health ward shield for 5 s.
  - Minor: Spirit Timber (Mạn Gỗ Linh). +10% ward efficiency.
  - Minor: Copper Sheathing (Bọc Đồng). +8% damage dampening while shielded.

### 4. Độ Hải (Swift Transit)
- **Small:** `travel_speed_pct` +1.5 · `escape_pct` +1.5
- **Stat notables:** Phá Sóng (Wave Cleaver): `travel_speed_pct` +2.5 · Rút Lui Nhanh (Swift Tack): `escape_pct` +2.5 · Thuận Thủy (Fair Current): `travel_speed_pct` +1.5, `khi_van` +1.5
- **Effects:**
  - **Major: Gale-Swift Disengage (Ngự Phong Phá Lãng).** Gain +15% escape chance and +10% evade for the first 6 s of combat.
  - Minor: Swift Oar (Chèo Mạnh). +15% world travel speed.
  - Minor: Slip the Reef (Thoát Hiểm). +12% escape chance.

### 5. Hải Triều (Tidal Surge)
- **Small:** `ward_efficiency_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Sóng Triều (Rising Tide): `ward_efficiency_pct` +2.5 · Nhịp Chèo (Oar Cadence): `art_speed_pct` +2.5 · Khí Hải (Sea Breath): `resist_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Tidal-Surge Replenish (Hải Triều Tụ Khí).** Every 4 s, gain 1 Water buff stack and restore 2% max linh lực.
  - Minor: Rising Swell (Lên Nước). +10% cast ward duration.
  - Minor: Sea Breeze (Gió Biển). +8% all resistances.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Unshaken Helm of the Spirit Ark (Bất Động Châu Lái)** | keystone | You cannot be knocked back; gain +20% status resistance and +15% timer resistance | Reduces critical damage by 15% | Bàn Lái |
| **Gale-Winged Spirit Sail (Ngự Phong Dực Phàm)** | keystone | When you evade, gain 1 Wind buff stack and +15% art speed for 4 s (once per 2 s) | Reduces block rating by 12 | Phong Phàm |
| **Aegis-Hull Vessel Ward (Linh Phiệt Thiên Tráo)** | keystone | Your cast wards gain +25% efficiency and +25% duration; while shielded, gain +12% evade | Reduces basic attack damage by 10% | Thuyền Tráo |

## Rivalries & Synergies

- **Rival:** `phien_thuyen` (*Gale-Winged Spirit Sail*) vs `thien_luoi` (*Heavenly Silk Snare-Ward*), `vo_giap` (*Ironclad Xuanwu Bastion*), and `ren` (*Hundredfold Tempered Edge*).
- **Synergies:** Pairs with Wind/Water evasion arts and fast-casting talisman or movement builds.

## World Trial

- **`ev_dao_trial_phien_thuyen`** (`on_secret_realm` at `port`, `river`, `lake`): An unmanned rune-carved spirit vessel holding steady in churning rapids. Offers Glimpse (`phien_thuyen`), Resonance (+1 tree point), Dao Slip (`phien_thuyen`), or a quiet departure.
