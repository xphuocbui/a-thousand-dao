# 185 · Kinh Mạch Đạo · *Bát Mạch Thông Thiên* (Way of Meridian Architecture)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_kinh_mach`
> **Road:** Kinh Lạc Lộ (`art_speed_pct` +2.0)
> **Theme stats:** `art_speed_pct`, `basic_speed_pct`, `status_resist_pct`, `timer_resist_pct`, `linh_luc_regen_pct`, `art_cost_pct`, `pierce_pct`, `resist_pct`

## Build directions

1. **Unsealed Conduit.** Stack status and timer resistance alongside Unsealed Eight Vessels to shrug off Sealed Meridian, Qi Disruption, and Slowed Time.
2. **Microcosmic Orbit Cycling.** Trigger batch-end cleansing and qi restoration every time an art cycle finishes.
3. **Collateral Tempo.** Weave fast basic hits into art-speed bursts for seamless, uninterrupted rotations.

## Facets

### 1. Chính Mạch (Main Channels)
- **Small:** `art_speed_pct` +1.5 · `linh_luc_regen_pct` +1.5
- **Stat notables:** Thập Nhị Kinh (Twelve Channels): `art_speed_pct` +2.5 · Thông Suốt (Clear Conduit): `linh_luc_regen_pct` +2.5 · Chuyển Nhịp (Smooth Shift): `art_speed_pct` +1.5, `art_cost_pct` +1.5
- **Effects:**
  - **Major: Twelve-Channel Flow (Thập Nhị Chính Mạch).** Gain +15% art speed and +10% linh lực regeneration.
  - Minor: Open Channel (Mở Đường Khí). +8% art speed.
  - Minor: Smooth Conduction (Dẫn Khí Êm). -6% art linh lực cost.

### 2. Kỳ Kinh (Extraordinary Vessels)
- **Small:** `status_resist_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Nhâm Đốc Nhị Mạch (Ren-Du Vessels): `status_resist_pct` +2.5 · Hộ Mạch (Vessel Guard): `resist_pct` +2.5 · Bất Bại Chi Mạch (Unbroken Vessel): `status_resist_pct` +1.5, `timer_resist_pct` +1.5
- **Effects:**
  - **Major: Extraordinary Vessel Guard (Xung Đới Hộ Mạch).** +18% status resistance and +15% timer resistance.
  - Minor: Anti-Seal (Chống Phong Bế). +12% status resistance.
  - Minor: Steady Vessel (Mạch Vững). +8% all resistances.

### 3. Lạc Huyệt (Collaterals & Nodes)
- **Small:** `basic_speed_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Nhánh Mạch (Collateral Branch): `basic_speed_pct` +2.5 · Xuyên Huyệt (Node Pierce): `pierce_pct` +2.5 · Liên Lạc (Interlinked Nodes): `basic_speed_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Collateral Relay (Lạc Mạch Tương Sinh).** Every 4 basic hits grant +12% art speed for 3 s (once per 3 s).
  - Minor: Quick Impulse (Phát Kình Nhanh). +8% basic speed.
  - Minor: Pierce Node (Đâm Thấu Huyệt). +8% pierce.

### 4. Chu Thiên (Microcosmic Orbit)
- **Small:** `art_speed_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Tiểu Chu Thiên (Small Orbit): `art_speed_pct` +2.5 · Tuần Hoàn Nội Mạch (Inner Loop): `linh_luc_regen_pct` +2.5 · Khí Tẩy Kinh Lạc (Meridian Wash): `resist_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Microcosmic Orbit (Tiểu Chu Thiên Tuần Hoàn).** When an art batch ends, restore 2.5% max linh lực and gain +8% all resistances for 3 s.
  - Minor: Closed Loop (Vòng Khí Kín). +10% linh lực regeneration.
  - Minor: Meridian Clearance (Đả Thông Kỳ Mạch). +8% cultivation speed in seclusion.

### 5. Thông Thuận (Unblocked Flow)
- **Small:** `timer_resist_pct` +1.5 · `art_cost_pct` +1.5
- **Stat notables:** Bất Trì (Unstalled): `timer_resist_pct` +2.5 · Lưu Loát (Fluid Cast): `art_cost_pct` +2.5 · Thông Thiên Mạch (Sky Conduit): `art_speed_pct` +2.0, `pierce_pct` +1.5
- **Effects:**
  - **Major: Unblocked Conduit (Kinh Mạch Thông Sướng).** Every 6 s, cleanse 1 debuff and gain +10% art speed for 3 s.
  - Minor: Delay Resistance (Kháng Trì Trệ). +12% timer resistance.
  - Minor: Fluid Release (Xuất Chiêu Thuận Tay). -8% art linh lực cost.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Unsealed Eight Vessels (Bát Mạch Bất Phong)** | keystone | Immune to Sealed Meridian and Qi Disruption; gain +18% status resistance | Crit damage is reduced by 12% | Kỳ Kinh |
| **Great Microcosmic Orbit (Đại Chu Thiên Vận Chuyển)** | keystone | Every time an art batch ends, cleanse 1 debuff and restore 4% max linh lực | Block rating is reduced by 12 | Chu Thiên |
| **Lightning Meridian Conduit (Thông Kinh Đoạn Tắc)** | keystone | Gain +25% art speed and +30% timer resistance | Max health is reduced by 12% | Thông Thuận |

## Rivalries & Synergies

- **Synergies:** Counters meridian-sealing enemies (`cham_needle`) and pairs cleanly with rapid art-cycling builds (`van_phap`, `thai_so`).

## World Trial

- **`ev_dao_trial_kinh_mach`** (`on_breakthrough` at `sect`, `ruin`, `cave_abode`): A glowing jade meridian relief revealed on a cliffside during a breakthrough shift. Offers Glimpse (`kinh_mach`), Resonance (+1 tree point), Dao Slip (`kinh_mach`), or a calm departure.
