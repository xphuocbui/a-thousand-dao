# 230 · Chỉ Giản Đạo · *Tiễn Chỉ Thành Binh* (Way of Paper Figures)

> **Category:** `craft` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_chi_paper`
> **Road:** Tiễn Chỉ Lộ (`evade_pct` +2.0)
> **Theme stats:** `evade_pct`, `talisman_power_pct`, `talisman_success`, `talisman_keep_pct`, `art_speed_pct`, `body_shield_pct`, `crit_chance_pct`, `than_thuc_pct`

## Build directions

1. **Paper Decoy Rotation.** Summon folded paper decoys at fight start, every 8–9 s, and every 3 arts to soak lethal blows.
2. **Igniting Ash Retaliation.** Punish attackers who strike your decoys with Ghost Fire stacks, return damage, and fiery counter sparks.
3. **Talisman Craft & Speed.** Accelerate talisman art casting while improving talisman crafting success, preservation, and ink economy.

## Facets

### 1. Tiễn Hình (Folded Decoy)
- **Small:** `evade_pct` +1.5 · `body_shield_pct` +1.5
- **Stat notables:** Cắt Giấy (Crisp Cut): `evade_pct` +2.5 · Gấp Hình (Folded Form): `body_shield_pct` +2.5 · Thế Thân (Stand-In): `evade_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Folded Paper Decoy (Tiễn Chỉ Thế Thân).** On fight start and every 9 s, summon a paper decoy (8% max health) for 6 s to absorb incoming hits.
  - Minor: Light Paper (Giấy Nhẹ). +6% evade.
  - Minor: Neat Fold (Gấp Gọn). When your decoy is struck, gain +10% evade for 3 s.

### 2. Hỏa Phần (Igniting Paper)
- **Small:** `crit_chance_pct` +1.5 · `talisman_power_pct` +1.5
- **Stat notables:** Bén Lửa (Tinder Edge): `crit_chance_pct` +2.5 · Tro Nóng (Hot Ash): `talisman_power_pct` +2.5 · Lửa Giấy (Paper Spark): `crit_chance_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Igniting Paper Ash (Phần Chỉ Hóa Hỏa).** When your decoy is struck, inflict 1 Ghost Fire stack on the attacker for 4 s and deal 20% return damage.
  - Minor: Glowing Ember (Tàn Tro). +10% Fire damage.
  - Minor: Flash Flare (Cháy Bùng). Your crits inflict 1 Ghost Fire stack for 3 s (once per 2 s).

### 3. Phù Chỉ (Talisman Paper)
- **Small:** `talisman_power_pct` +1.5 · `talisman_success` +1.5
- **Stat notables:** Giấy Phù Vàng (Yellow Talisman): `talisman_power_pct` +2.5 · Vẽ Nét Liền (Steady Brush): `talisman_success` +2.5 · Giữ Mực (Ink Retention): `talisman_keep_pct` +2.0, `talisman_power_pct` +1.5
- **Effects:**
  - **Major: Talisman-Paper Surge (Phù Chỉ Tốc Triển).** Talisman arts cast +18% faster; when you fire an art, gain +10% ward efficiency for 4 s.
  - Minor: Talisman Craft (Khéo Vẽ Phù). +12% talisman crafting success.
  - Minor: Preserve Talisman (Giữ Bùa). +10% talisman preservation chance.

### 4. Khéo Tay (Nimble Fold)
- **Small:** `art_speed_pct` +1.5 · `evade_pct` +1.5
- **Stat notables:** Ngón Tay Nhanh (Nimble Fingers): `art_speed_pct` +2.5 · Lướt Gió (Paper Glide): `evade_pct` +2.5 · Gấp Nhanh (Quick Crease): `art_speed_pct` +1.5, `than_thuc_pct` +1.5
- **Effects:**
  - **Major: Nimble-Fold Replenish (Xảo Thủ Thôi Chỉ).** When your decoy is struck, restore 3% max linh lực and gain +10% art speed for 3 s.
  - Minor: Quick Hand (Nhanh Tay). +8% art speed.
  - Minor: Ink Economy (Tiết Mực). +10% talisman ink efficiency.

### 5. Thiên Biến (Thousand Figures)
- **Small:** `than_thuc_pct` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Chia Thần (Split Intent): `than_thuc_pct` +2.5 · Bóng Giấy (Paper Mirage): `crit_chance_pct` +2.5 · Vạn Hình (Myriad Shapes): `than_thuc_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Layered Paper Mirage (Tiễn Chỉ Điệp Ảnh).** Every 3 arts you fire, summon a 6% max-health paper decoy for 5 s.
  - Minor: Sharp Focus (Thần Thức Sáng). +8% soul resistance.
  - Minor: Misdirection (Đánh Lạc Hướng). +4% critical chance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ten-Thousand Folded Paper Soldiers (Vạn Chỉ Hóa Binh)** | keystone | On fight start and every 8 s, fold a 10% max-health paper decoy for 6 s; gain +10% evade while a decoy is struck | Reduces max health by 10% | Tiễn Hình |
| **Ash-and-Flame Paper Ignition (Phần Chỉ Quỷ Hỏa)** | keystone | Whenever your decoy is struck, inflict 2 Ghost Fire stacks (4 s) and unleash a fiery counter spark (`c_trig` 0.40, once per 1 s) | Reduces block rating by 12 | Hỏa Phần |
| **Spirit-Inked Paper Substitution (Linh Mặc Thế Thân)** | keystone | When you drop below 40% health, immediately fold a 14% max-health decoy for 5 s and gain +20% evade for 4 s (once per 14 s) | Reduces all resistances by 10% | Thiên Biến |

## Rivalries & Synergies

- **Rival:** `chi_paper` (*Ten-Thousand Folded Paper Soldiers*) vs `vo_giap` (*Ironclad Xuanwu Bastion*) and `ren` (*Hundredfold Tempered Edge*).
- **Synergies:** Synergizes with talisman-casting arts, Fire/Ghost Fire setups, and evade-centric builds.

## World Trial

- **`ev_dao_trial_chi_paper`** (`on_tribulation_end` at `town`, `ruin`, `sect`): An intact folded paper figure resting beside wet-inked yellow talisman sheets after a tribulation. Offers Glimpse (`chi_paper`), Resonance (+1 tree point), Dao Slip (`chi_paper`), or a quiet departure.
