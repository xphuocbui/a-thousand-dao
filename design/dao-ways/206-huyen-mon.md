# 206 · Huyền Môn Đạo · *Huyền Môn Độn Ảnh* (Way of the Arcane Gate)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_huyen_mon`
> **Road:** Huyền Môn Lộ (`art_speed_pct` +2.0)
> **Theme stats:** `art_speed_pct`, `evade_pct`, `ward_efficiency_pct`, `cast_ward_duration_pct`, `escape_pct`, `basic_speed_pct`, `stealth`, `than_thuc_pct`

## Build directions

1. **Blink-Speed Opening.** Stack *Opening-Gate Haste* and *One Step Through the Arcane Gate* to frontload +70% opening haste and halved art costs in the first 5 s.
2. **Untargetable Mirage.** Combine *Arcane Gate Blink*, *Veil-Crossing Step*, and *Hundred-Gate Mirage* to slip attacks with Veiled, Untargetable, and mirage decoys.
3. **Gatekeeper's Ward.** Generate ward shields on every art cast (*Gatekeeper's Barrier*) to unlock +20% evade and +15% resistances via *Unbreachable Gate Threshold*.

## Facets

### 1. Khai Môn (Opening the Gate)
- **Small:** `art_speed_pct` +1.5 · `basic_speed_pct` +1.0
- **Stat notables:** Mở Cổng (Open the Threshold): `art_speed_pct` +2.5 · Tiên Thủ (First Step): `basic_speed_pct` +2.5 · Đoạt Tiên (Seize the Opening): `art_speed_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Opening-Gate Haste (Khai Môn Tiên Phát).** On fight start, gain +35% opening haste and +15% art speed for 5 s.
  - Minor: First Stride (Bước Đầu). +10% art speed.
  - Minor: Shadow-Step Cadence (Nhanh Hơn Một Nhịp). +8% basic speed.

### 2. Độn Ảnh (Blinking Threshold)
- **Small:** `evade_pct` +1.5 · `stealth` +1.5
- **Stat notables:** Ảnh Môn (Shadow Threshold): `evade_pct` +2.0 · Ẩn Thân (Veiled Step): `stealth` +2.0 · Lướt Cổng (Portal Slip): `evade_pct` +1.5, `escape_pct` +1.5
- **Effects:**
  - **Major: Arcane Gate Blink (Huyền Môn Độn Ảnh).** When you evade an attack, become Veiled for 2 s and gain +15% art speed for 3 s (once per 3 s).
  - Minor: Flicker (Thoắt Ẩn). +6% evade.
  - Minor: Dim Silhouette (Mờ Bóng). +10% stealth in world travel.

### 3. Hộ Môn (Gatekeeper's Ward)
- **Small:** `ward_efficiency_pct` +1.5 · `cast_ward_duration_pct` +1.5
- **Stat notables:** Ngưỡng Cửa (Threshold Ward): `ward_efficiency_pct` +2.5 · Trụ Môn (Gate Pillar): `cast_ward_duration_pct` +2.5 · Kiên Môn (Locked Gate): `ward_efficiency_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Gatekeeper's Barrier (Huyền Môn Hộ Tráo).** Every time you fire an art, gain a 5% max health ward shield for 3 s (once per 3 s).
  - Minor: Gate Cloak (Áo Tráo). +10% ward efficiency.
  - Minor: Hold the Sill (Giữ Cửa). +12% cast ward duration.

### 4. Xuyên Giới (Crossing the Veil)
- **Small:** `than_thuc_pct` +1.5 · `escape_pct` +1.5
- **Stat notables:** Thần Thức Môn (Mind's Gate): `than_thuc_pct` +2.5 · Thoát Thân (Slip Away): `escape_pct` +2.5 · Vượt Ngưỡng (Cross the Sill): `art_speed_pct` +1.5, `than_thuc_pct` +1.5
- **Effects:**
  - **Major: Veil-Crossing Step (Xuyên Giới Vô Tung).** Every 7 s, gain 1.2 s of Untargetable and cleanse 1 debuff.
  - Minor: Gate Escape (Độn Tẩu). +12% escape chance.
  - Minor: Veiled Byway (Mở Lối Tắt). +10% travel speed on the world map.

### 5. Bách Môn (Hundred-Gate Maze)
- **Small:** `evade_pct` +1.5 · `ward_efficiency_pct` +1.0
- **Stat notables:** Mê Môn (Labyrinth Gate): `evade_pct` +2.0 · Trùng Môn (Nested Portals): `ward_efficiency_pct` +2.5 · Loạn Ảnh (Mirage Door): `basic_speed_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Hundred-Gate Mirage (Bách Môn Mê Trận).** On fight start and every 9 s, summon a mirage decoy to absorb incoming strikes.
  - Minor: Gate Mirage (Ảo Ảnh). When your decoy is struck, gain +12% evade for 3 s.
  - Minor: Lost Trail (Mê Tung). +10% cast ward duration.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **One Step Through the Arcane Gate (Nhất Bộ Đăng Môn)** | keystone | Gain +70% opening haste and -50% art linh lực cost for the first 5 s of combat | After 12 s in combat, art speed is reduced by 10% | Khai Môn |
| **Unbreachable Gate Threshold (Huyền Môn Bất Phá)** | keystone | While you have a ward shield, gain +20% evade and +15% all resistances | Your basic attack speed is reduced by 12% | Hộ Môn |
| **Ten-Thousand-Realm Blink (Vạn Giới Độn Ảnh)** | keystone | Every time you evade, unleash a free arcane gate bolt (`c_trig` 0.45, once per 1.5 s) | Your max health is reduced by 12% | Xuyên Giới |

## Rivalries & Synergies

- **Rival:** `huyen_mon` (*One Step Through the Arcane Gate*) vs `thien_co` (*Shifting the Astral Dipper*) — explosive opening-gate burst vs clockwork tempo suppression.
- **Synergies:** Pairs naturally with `lien_hoan` (rapid art chaining) and `cham_needle` (evade-triggered counter hits).

## World Trial

- **`ev_dao_trial_huyen_mon`** (`on_secret_realm` at `ruin`, `sect`, `wild`): A solitary stone doorframe standing in thick mist, its threshold shifting between distant horizons. Offers Glimpse (`huyen_mon`), Resonance (+1 tree point), Dao Slip (`huyen_mon`), or a cautious detour.
