# 114 · Khôi Lỗi Đạo · *Cơ Quan Bách Biến* (Way of the Automaton)

> **Category:** `craft` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_khoi_loi`
> **Road:** Cơ Quan Lộ (`artifact_power_pct` +2.0)
> **Theme stats:** `artifact_power_pct`, `artifact_attack_pct`, `artifact_defense_pct`, `companion_power_pct`, `companion_speed_pct`, `companion_health_pct`, `block_rating`, `evade_pct`

## Build directions

1. **Clockwork Decoy Shell.** Maintain cycling automaton shells that reduce incoming damage while shielded.
2. **Synchronized Volley.** Pair high companion speed and artifact power with extra clockwork bolts triggered every 4 hits or on block/evade.
3. **Perpetual Gearwork.** Outlast foes through periodic mechanical self-repair and rising block rating.

## Facets

### 1. Khôi Giáp (Puppet Shell)
- **Small:** `artifact_defense_pct` +1.5 · `block_rating` +1.5
- **Stat notables:** Vỏ Gỗ Thần (Spiritwood Shell): `artifact_defense_pct` +2.5 · Khớp Sắt (Iron Joint): `block_rating` +2.5 · Giáp Cơ Quan (Clockwork Plate): `artifact_defense_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Puppet-Shell Guard (Khôi Giáp Hộ Chủ).** At fight start and every 12 s, gain a 6% max-health shell shield for 6 s.
  - Minor: Riveted Seam (Đinh Tán Chắc). +10 block rating.
  - Minor: Bronze Frame (Khung Đồng). +10% artifact defense.

### 2. Cơ Quan (Clockwork Springs)
- **Small:** `companion_speed_pct` +1.5 · `evade_pct` +1.5
- **Stat notables:** Dây Cót Căng (Wound Spring): `companion_speed_pct` +2.5 · Lách Mình (Pivot Step): `evade_pct` +2.5 · Chuyển Nhịp (Gear Shift): `companion_speed_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Clockwork Pivot (Linh Xảo Cơ Quan).** When you evade or block an attack, fire a counter clockwork dart (`c_trig` 0.35, once per 1.5 s).
  - Minor: Swift Gear (Bánh Răng Nhanh). +12% companion speed.
  - Minor: Swivel Axis (Trục Xoay). +6% evade.

### 3. Đồng Tâm (Synchronized Volley)
- **Small:** `artifact_power_pct` +1.5 · `artifact_attack_pct` +1.5
- **Stat notables:** Hợp Nhịp (Synced Gear): `artifact_power_pct` +2.5 · Nỏ Liên Châu (Repeating Bolt): `artifact_attack_pct` +2.5 · Phối Hợp (Joint Strike): `artifact_power_pct` +1.5, `companion_power_pct` +1.5
- **Effects:**
  - **Major: Synchronized Automaton Volley (Cơ Quan Tề Phát).** Every 4 hits you land trigger an extra clockwork bolt (`c_trig` 0.40) and grant +10% companion power for 4 s.
  - Minor: Coiled Tension (Lò Xo Nén). +10% artifact power.
  - Minor: Mechanical Bolt (Mũi Tên Máy). +10% artifact attack.

### 4. Tu Bổ (Mechanical Repair)
- **Small:** `companion_health_pct` +1.5 · `artifact_defense_pct` +1.5
- **Stat notables:** Thay Khớp (Replace Joint): `companion_health_pct` +2.5 · Dầu Bôi Trơn (Lubricated Core): `artifact_defense_pct` +2.5 · Bền Bỉ (Tireless Frame): `companion_health_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Self-Repairing Gearwork (Tự Động Tu Bổ).** Every 5 s, repair 2.5% max health and gain +10% block rating for 4 s.
  - Minor: Cypress Core (Gỗ Bách). +12% companion health.
  - Minor: Double Casing (Vỏ Kép). Reduce incoming hit damage by 8% while shielded.

### 5. Thiên Cơ (Master Puppeteer)
- **Small:** `companion_power_pct` +1.5 · `artifact_power_pct` +1.5
- **Stat notables:** Tơ Vô Hình (Invisible Strings): `companion_power_pct` +2.5 · Linh Hạch (Spirit Core): `artifact_power_pct` +2.5 · Điều Khiển (Fine Control): `companion_power_pct` +1.5, `companion_speed_pct` +1.5
- **Effects:**
  - **Major: Heavenly Puppet Strings (Thiên Cơ Dẫn Tuyến).** +15% companion power and +15% companion speed; your hits apply Off-Guard for 2 s (once per 5 s).
  - Minor: Nimble Fingers (Ngón Khéo). +10% companion power.
  - Minor: Brass Lens (Mắt Máy). +10% accuracy.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Substitute Automaton Shell (Thế Thân Khôi Lỗi)** | keystone | At fight start and every 14 s, gain an 8% max-health decoy shell; while shielded, reduce damage taken by 20% | Your incoming healing is reduced by 15% | Khôi Giáp |
| **Hundred-Gear Synchronized Volley (Bách Cơ Tề Phát)** | keystone | Every 4 hits you land fire a clockwork bolt (`c_trig` 0.45) and grant +20% companion speed | Your evade is reduced by 10% | Đồng Tâm |
| **Perpetual Clockwork Core (Vĩnh Động Cơ Tâm)** | keystone | Every 4 s, repair 3.5% max health and gain +12 block rating | Your linh lực regeneration is reduced by 15% | Tu Bổ |

## Rivalries & Synergies

- **Rival:** `khoi_loi` (*Substitute Automaton Shell*) vs `tu_bao` (*Ten Thousand Treasures Converge*) — clockwork decoy shell against opulent relic barrage.
- **Synergies:** Pairs naturally with artifact and companion builds.

## World Trial

- **`ev_dao_trial_khoi_loi`** (`on_secret_realm` at `ruin`, `forge`, `cave`): A dormant cypress-wood puppet surrounded by bronze gears and an open spirit core. Offers Glimpse (`khoi_loi`), Resonance (+1 tree point), Dao Slip (`khoi_loi`), or a quiet departure.
