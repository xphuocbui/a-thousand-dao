# 270 · Quy Ẩn Đạo · *Quy Ẩn Sơn Lâm* (Way of Returning to the Vale)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_quy_an`
> **Road:** Quy Ẩn Lộ (`escape_pct` +2.5)
> **Theme stats:** `escape_pct`, `stealth`, `evade_pct`, `travel_speed_pct`, `crit_chance_pct`, `accuracy_pct`, `health_regen_pct`, `herb_growth_pct`

## Build directions

1. **Mist-Veiled Ambush.** Enter Veiled at fight start and re-enter Veiled periodically to stack +25% evade, +20% crit chance, and guaranteed-crit ambush strikes.
2. **Pursuer Punish.** Turn every evaded strike into a heal, +18% crit chance, and a free counter-ambush hit that inflicts Off-Guard.
3. **Hermit's Escape.** Guarantee escapes from non-forced duels while sustaining steadily with pine-wind pulse healing and herb-field bonuses.

## Facets

### 1. Ẩn Tích (Veiled Footprints)
- **Small:** `stealth` +2.0 · `evade_pct` +1.5
- **Stat notables:** Khuất Bóng (Fade in Mist): `stealth` +3.0 · Tránh Mũi (Slip the Edge): `evade_pct` +2.5 · Lẩn Rừng (Forest Cover): `stealth` +1.5, `escape_pct` +1.5
- **Effects:**
  - **Major: Mountain Mist Veil (Sơn Lâm Ẩn Thân).** At fight start, gain Veiled for 4 s and +15% evade while Veiled.
  - Minor: Moss Cloak (Áo Rêu Xanh). +12 stealth.
  - Minor: Vale-Bound Step (Lùi Một Bước). +5% evade.

### 2. Thoái Lui (Graceful Retreat)
- **Small:** `escape_pct` +2.0 · `travel_speed_pct` +1.5
- **Stat notables:** Rút Êm (Clean Exit): `escape_pct` +3.0 · Đường Rừng Quen (Familiar Trail): `travel_speed_pct` +2.5 · Nhường Ba Thước (Yield Three Paces): `escape_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Retreat to Advance (Dĩ Thoái Vi Tiến).** When you evade an attack, gain +18% crit chance on your next strike and restore 2% max health (once per 2 s).
  - Minor: Know When to Yield (Biết Thời Thoái). +12% escape chance.
  - Minor: Mountain Shortcut (Đường Tắt Núi). +10% travel speed.

### 3. Phản Sát (Punishing the Pursuer)
- **Small:** `crit_chance_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Bẫy Đá (Rockfall Ambush): `crit_chance_pct` +2.5 · Nhắm Kẻ Đuổi (Aim at the Chaser): `accuracy_pct` +2.5 · Đánh Lén (Ambush Cut): `crit_chance_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Punish the Pursuer (Truy Kích Tất Phạt).** When the enemy misses you or fires an art while you are Veiled, fire a counter-ambush hit (`c_trig` 0.45, once per 2 s) that applies Off-Guard.
  - Minor: Forest Arrow (Mũi Tên Rừng). +10% accuracy.
  - Minor: Sudden Strike (Đòn Bất Ngờ). +6% crit chance.

### 4. Sơn Cư (Mountain Hermitage)
- **Small:** `health_regen_pct` +1.5 · `herb_growth_pct` +2.0
- **Stat notables:** Suối Núi (Mountain Spring): `health_regen_pct` +2.5 · Vườn Thảo Dược (Hermit Herb Patch): `herb_growth_pct` +3.0 · Tĩnh Cư (Quiet Abode): `health_regen_pct` +1.5, `stealth` +1.5
- **Effects:**
  - **Major: Pine-Wind Recovery (Tùng Phong Dưỡng Thần).** Every 4 s pulse while above 40% linh lực, heal 2.5% max health and gain Veiled for 1.5 s (once per 8 s).
  - Minor: Pine Needle Tea (Trà Thông). +10% health regeneration.
  - Minor: Herb Cultivation (Trồng Thuốc). +12% herb field growth.

### 5. Ẩn Thế (Hidden from the World)
- **Small:** `evade_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Vô Ảnh (No Shadow): `evade_pct` +2.5 · Tĩnh Quan (Quiet Watch): `accuracy_pct` +2.5 · Về Núi (Return to the Peaks): `escape_pct` +1.5, `health_regen_pct` +1.5
- **Effects:**
  - **Major: Hidden in Deep Peaks (Thâm Sơn Bất Lộ).** While Veiled, your hits deal +20% more damage and ignore 25% block.
  - Minor: Pine Shadow (Bóng Tùng). +10% evade while above 50% health.
  - Minor: Leave the Roads (Rời Bụi Trần). Reduces hostile encounter frequency while traveling.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Vanish Into the Vale (Quy Ẩn Vô Tung)** | keystone | Every 8 s, gain Veiled for 3 s; while Veiled, gain +25% evade and +20% crit chance | Reduces your maximum health by 10% | Ẩn Tích |
| **Shun the Solid, Strike the Hollow (Tị Thực Kích Hư)** | keystone | Guaranteed escape from non-forced duels, and in combat every evade restores 4% max health and 4% max linh lực (once per 2 s) | You deal 12% less damage to targets that have not missed you | Thoái Lui |
| **Mountain Shade Ambush (Sơn Quỷ Phục Kích)** | keystone | Your first hit out of Veiled is a guaranteed crit dealing +35% more damage and applying Snared for 3 s | Reduces your defense by 15% | Phản Sát |

## Rivalries & Synergies

- **Rival:** `van_hoi` (*Ten Thousand Questions Read Every Art*) vs `quy_an` (*Vanish Into the Vale*) — relentless dissection vs vanishing without a trace.
- **Synergies:** Pairs seamlessly with stealth, crit-ambush, and evade-counter builds.

## World Trial

- **`ev_dao_trial_quy_an`** (`on_discover` at `mountain`, `herb_valley`, `wild`): A weathered thatched hermitage veiled in pine mist with a cold teapot and moss cloak on the porch. Offers Glimpse (`quy_an`), Resonance (+1 tree point), Dao Slip (`quy_an`), or a quiet descent down the mountain.
