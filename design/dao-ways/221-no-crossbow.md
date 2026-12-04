# 221 · Nỏ Đạo · *Liên Nỏ Phá Giáp* (Way of the Repeating Arbalest)

> **Category:** `arms` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_no_crossbow`
> **Road:** Liên Nỏ Lộ (`pierce_pct` +2.0)
> **Theme stats:** `pierce_pct`, `accuracy_pct`, `basic_speed_pct`, `attack_pct`, `crit_chance_pct`, `resist_pen_pct`, `art_speed_pct`, `crit_damage_pct`

## Build directions

1. **Bolt Magazine Salvo.** Load 5 bolts via *Repeating Bolt Magazine* (and top up 2 bolts per art with *Rapid Lever Burst*) to unleash rapid multi-bolt salvos, upgraded to 3 bolts under *Ten-Bolt Repeating Arbalest*.
2. **Bodkin Armor-Piercing.** Stack *Heavy Bodkin Penetration* and *Siege-Breaker Quarrel* to punch straight through heavy wards and block-tanks.
3. **Suppressive Pinning.** Pin down evasive foes with *Suppressive Bolt Hail* (Snared + Exposed) and *Hundred-Pace Precision Bolt*.

## Facets

### 1. Nạp Tiễn (Bolt Magazine)
- **Small:** `basic_speed_pct` +1.5 · `accuracy_pct` +1.0
- **Stat notables:** Hộp Tên (Bolt Box): `basic_speed_pct` +2.5 · Lên Dây (Cock the String): `accuracy_pct` +2.5 · Nạp Nhanh (Swift Reload): `basic_speed_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Repeating Bolt Magazine (Liên Nỏ Nạp Hộp).** Each hit loads 1 Bolt into your magazine (cap 5); at 5 Bolts, empty the magazine to fire a rapid 2-bolt salvo (`c_trig` 0.35 each) with +15% pierce.
  - Minor: Taut Bowstring (Dây Cung Căng). +8% basic speed.
  - Minor: Straight Rail (Đường Ngắm Thẳng). +10% accuracy.

### 2. Phá Giáp Tiễn (Bodkin Bolt)
- **Small:** `pierce_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Mũi Tên Thép (Steel Bodkin): `pierce_pct` +2.5 · Xuyên Khiên (Shield-Bore): `resist_pen_pct` +2.5 · Mũi Nặng (Heavy Quarrel): `attack_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Heavy Bodkin Penetration (Trọng Nỏ Xuyên Giáp).** Your hits gain +16% armor penetration and +14% ward bypass.
  - Minor: Bore Through (Bắn Thủng). +10% pierce.
  - Minor: Split the Buckler (Phá Lớp Chắn). Your crits apply 1 Sundered stack for 3 s (once per 1.5 s).

### 3. Liên Xạ (Rapid Trigger)
- **Small:** `art_speed_pct` +1.5 · `crit_chance_pct` +1.0
- **Stat notables:** Cò Nhạy (Hair-Trigger Lever): `art_speed_pct` +2.5 · Bắn Chụm (Tight Grouping): `crit_chance_pct` +2.0 · Bắn Liên Thanh (Volley Cadence): `basic_speed_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Rapid Lever Burst (Liên Châu Xạ Kích).** When you fire an art, immediately load 2 Bolts into your magazine and gain +12% basic speed for 4 s.
  - Minor: Quick Lever (Bật Cò Nhanh). +8% art speed.
  - Minor: Vital Sight (Nhắm Điểm Yếu). +6% critical chance.

### 4. Viễn Xạ (Long-Range Sight)
- **Small:** `accuracy_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Ngắm Xa (Distant Mark): `accuracy_pct` +2.5 · Xuyên Gió (Wind-Cutting Bolt): `crit_damage_pct` +3.0 · Điểm Chuẩn (Zeroed Sight): `attack_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Hundred-Pace Precision Bolt (Bách Bộ Xuyên Dương).** Your hits ignore 30% of the foe's evade and deal +15% critical damage.
  - Minor: True Fletching (Cánh Tên Thẳng). +12% critical damage.
  - Minor: Arbalest Craft (Chế Tạo Nỏ). +8% refining success.

### 5. Áp Chế (Suppressive Volley)
- **Small:** `attack_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Mưa Tên (Bolt Hail): `attack_pct` +2.5 · Đè Thế (Pinning Fire): `pierce_pct` +2.5 · Không Cho Tiến (Wall of Bolts): `attack_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Suppressive Bolt Hail (Mưa Tiễn Áp Chế).** Each salvo bolt from your magazine applies 1 Snared stack for 3 s and 1 Exposed stack for 3 s.
  - Minor: Draw Weight (Lực Dây Nỏ). +8% attack.
  - Minor: Pin the Stride (Khóa Bước). Hits against Snared foes deal +10% damage.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ten-Bolt Repeating Arbalest (Thập Liên Thần Nỏ)** | keystone | Your Repeating Bolt Magazine fires 3 bolts on release instead of 2 and each bolt deals +18% more damage | Your evade is reduced by 15% | Nạp Tiễn |
| **Siege-Breaker Quarrel (Phá Thành Trọng Tiễn)** | keystone | Every 4th hit fires a heavy siege quarrel (`c_trig` 0.50) that ignores block and bypasses 35% of ward | Your basic speed is reduced by 10% | Phá Giáp Tiễn |
| **Bottomless Bolt Case (Vô Tận Tiễn Hạp)** | keystone | At combat start, begin with a full 5-Bolt magazine and gain +20% opening haste for 4 s | Your max health is reduced by 12% | Liên Xạ |

## Rivalries & Synergies

- **Rival:** `no_crossbow` (*Ten-Bolt Repeating Arbalest*) vs `song_kiem` (*Left Sunders, Right Slays*) — ranged magazine salvo vs close-quarters twin-blade polarity.
- **Synergies:** Pairs with fast art cycling to rapidly reload the bolt magazine.

## World Trial

- **`ev_dao_trial_no_crossbow`** (`on_discover` at `ruin`, `mountain`, `market`): An ironwood repeating arbalest on a weathered watchtower with a 5-bolt magazine and steel bodkin quarrels. Offers Glimpse (`no_crossbow`), Resonance (+1 tree point), Dao Slip (`no_crossbow`), or unstringing the bow respectfully.
