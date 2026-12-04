# 106 · Tán Đạo · *Linh Tán Khai Hợp* (Way of the Spirit Parasol)

> **Category:** `arms` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_tan_parasol`
> **Road:** Linh Tán Lộ (`block_rating` +2.0)
> **Theme stats:** `block_rating`, `evade_pct`, `attack_pct`, `art_speed_pct`, `ward_efficiency_pct`, `defense_pct`, `crit_chance_pct`, `resist_pct`

## Build directions

1. **Open-and-Shut Stance.** Alternate between Open Canopy (block + ward efficiency + linh lực recovery) and Closed Storm (damage + crit chance) every time you fire an art.
2. **Whirling Canopy.** Convert blocks and evades into spinning parasol arcs that apply Wind debuffs and Blinded.
3. **Silken Calm.** Cleanse debuffs and heal periodically across stance transitions.

## Facets

### 1. Khai Tán (Open Canopy)
- **Small:** `block_rating` +1.5 · `ward_efficiency_pct` +1.5
- **Stat notables:** Mở Tán (Spread the Ribs): `block_rating` +2.5 · Lọng Che (Canopy Shelter): `ward_efficiency_pct` +2.5 · Giữ Tráo (Canopy Ward): `defense_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Open Canopy Bastion (Tán Khai Hộ Chủ).** In Open Canopy stance, gain +20 block rating and +15% ward efficiency; blocking restores 1.5% max linh lực (once per 1.5 s).
  - Minor: Steel Ribs (Nan Tán Cứng). +8 block rating.
  - Minor: Rain Shield (Che Mưa Gió). +10% all resistances while shielded.

### 2. Hợp Tán (Closed Storm)
- **Small:** `attack_pct` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Thu Tán (Snap Shut): `attack_pct` +2.5 · Mũi Tán Nhọn (Parasol Spike): `crit_chance_pct` +2.5 · Đâm Xoáy (Spiral Thrust): `attack_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Closed Parasol Thrust (Tán Hợp Phá Phong).** In Closed Storm stance, your hits deal +18% more damage and gain +8% crit chance.
  - Minor: Iron Ferrule (Đầu Tán Sắc). +8% attack.
  - Minor: Wrist Flick (Xoay Cổ Tay). +6% art speed.

### 3. Chuyển Tán (Stance Alternation)
- **Small:** `art_speed_pct` +1.5 · `evade_pct` +1.0
- **Stat notables:** Đóng Mở Nhịp Nhàng (Rhythmic Fold): `art_speed_pct` +2.5 · Lướt Gió (Wind Glide): `evade_pct` +2.0 · Nhất Khai Nhất Hợp (Open and Shut): `art_speed_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Alternating Parasol Stance (Khai Hợp Vô Thường).** Each art fired toggles between Open Canopy and Closed Storm; on stance switch, gain a 5% max-health shield for 3 s and +12% art speed for 3 s.
  - Minor: Quick Pivot (Chuyển Thế Nhanh). +5% evade.
  - Minor: Gather the Gust (Thu Gió). Switching stance grants 1 Wind buff stack.

### 4. Toàn Tán (Spinning Canopy)
- **Small:** `evade_pct` +1.5 · `block_rating` +1.0
- **Stat notables:** Tán Xoay (Whirling Canopy): `evade_pct` +2.5 · Hất Đòn (Deflecting Rim): `block_rating` +2.5 · Vòng Gió (Wind Ring): `evade_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Whirling Canopy Deflection (Tán Toàn Phản Phong).** When you block or evade, fire a spinning parasol arc (`c_trig` 0.40, once per 1 s) and apply 1 Wind debuff stack.
  - Minor: Bladed Rim (Mép Tán Sắc). Your crits apply 1 Bleed stack for 3 s (once per 1.5 s).
  - Minor: Walk in the Rain (Dạo Dưới Mưa). +6% travel speed.

### 5. Hoa Tán (Blossom Canopy)
- **Small:** `resist_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Vẽ Hoa Lên Tán (Painted Silk): `resist_pct` +2.5 · Hương Tán (Silken Grace): `defense_pct` +2.5 · Bền Bỉ (Lacquered Frame): `ward_efficiency_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Blossom Canopy Calm (Hoa Tán Tịch Vũ).** Every 2nd stance switch cleanses 1 debuff from yourself and heals 2.5% max health.
  - Minor: Tough Silk (Lụa Bền). +8% defense.
  - Minor: Calm Beneath the Canopy (Tâm Tĩnh Dưới Tán). +8% all resistances.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Effortless Open and Shut (Khai Hợp Tự Tại)** | keystone | You gain both Open Canopy and Closed Storm bonuses simultaneously for 3 s after firing any art | Your arts cost 15% more linh lực | Chuyển Tán |
| **Ten-Thousand-Shadow Spinning Parasol (Thiên Toàn Vạn Ảnh Tán)** | keystone | Whirling Canopy Deflection has no cooldown and also applies 1 Blinded stack (once per 2 s) | Your basic attack speed is reduced by 20% | Toàn Tán |
| **Unbroken Spirit Parasol (Bất Phá Linh Tán)** | keystone | Your block chance is rolled twice (double block) while you hold an active ward shield | Your evade is set to 0 | Khai Tán |

## Rivalries & Synergies

- **Rival:** `quyen` (*Unbroken Ten-Fist Chain*) vs `tan_parasol` (*Unbroken Spirit Parasol*).
- **Synergies:** Bridges arms and defense, rewarding fast art-cycling and ward uptime.

## World Trial

- **`ev_dao_trial_tan_parasol`** (`on_arrive` at `city`, `sect`, `lake`): An oiled-paper spirit parasol turning slowly beneath old eaves in the rain. Offers Glimpse (`tan_parasol`), Resonance (+1 tree point), Dao Slip (`tan_parasol`), or a quiet departure.
