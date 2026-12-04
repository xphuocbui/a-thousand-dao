# 104 · Câu Đạo · *Ngân Câu Đoạt Khí* (Way of the Hook-Blade)

> **Category:** `arms` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_cau_sickle`
> **Road:** Ngân Câu Lộ (`accuracy_pct` +2.0)
> **Theme stats:** `accuracy_pct`, `attack_pct`, `crit_chance_pct`, `crit_damage_pct`, `resist_pen_pct`, `pierce_pct`, `block_rating`, `evade_pct`

## Build directions

1. **Hooked Disarm.** Catch enemy blows on the hook's guard to strip active buffs and apply Sundered.
2. **Drag the Evasive.** Lock down high-evade foes with Hooked and Snared, denying escape and landing guaranteed hits.
3. **Crescent Bloodletting.** Chain Bleed stacks into high crit damage and extra sickle grazes on Bleed ticks.

## Facets

### 1. Móc Ngang (Lateral Hook)
- **Small:** `accuracy_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Lưỡi Câu Sắc (Keen Hook): `attack_pct` +2.5 · Bắt Bóng (Catch the Shadow): `accuracy_pct` +2.5 · Kéo Lệch (Pull Off-Balance): `accuracy_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Hook-and-Snare (Câu Hoàn Khóa Bộ).** Your hits apply Hooked for 3 s (once per 4 s), preventing escape and setting the target off-guard.
  - Minor: Catch the Seam (Gài Mũi). +10% accuracy.
  - Minor: Quick Tug (Giật Nhẹ). When your attack is evaded, gain +15% accuracy for 3 s.

### 2. Đoạt Binh (Disarming Catch)
- **Small:** `block_rating` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Khóa Cổ Tay (Wrist Lock): `block_rating` +2.5 · Tước Giáp (Strip the Plate): `pierce_pct` +2.5 · Đoạt Thế (Seize the Stance): `block_rating` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Silver Hook Disarm (Ngân Câu Đoạt Thế).** When you block an attack, strip 1 buff from the attacker and apply 1 Sundered stack for 4 s (once per 1.5 s).
  - Minor: Parry Hook (Gạt Lưỡi). +8 block rating.
  - Minor: Tear the Aura (Xé Hộ Khí). Your crits strip 1 buff from the foe (once per 2 s).

### 3. Kéo Ảnh (Dragging the Evasive)
- **Small:** `accuracy_pct` +1.5 · `evade_pct` +1.0
- **Stat notables:** Bắt Gió (Catch the Wind): `accuracy_pct` +2.5 · Trói Bước (Bind the Step): `evade_pct` +2.0 · Lưới Câu (Hook Net): `accuracy_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Shadow-Dragging Hook (Truy Ảnh Câu Hồn).** Your hits apply 1 Snared stack for 3 s (once per 1 s) and deal +15% more damage against Hooked or Snared foes.
  - Minor: Trip Step (Cản Bước). +10% accuracy against evasive targets.
  - Minor: Track the Trail (Đuổi Dấu). +8% hunting yield in the wild.

### 4. Liêm Huyết (Sickle Bloodletting)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Vành Trăng Khuyết (Crescent Edge): `crit_chance_pct` +2.5 · Xé Vết Thương (Rending Curve): `crit_damage_pct` +3.0 · Lưỡi Liêm Đỏ (Crimson Sickle): `attack_pct` +1.5, `crit_damage_pct` +2.0
- **Effects:**
  - **Major: Crescent Sickle Rend (Nguyệt Liêm Xé Mạch).** Your crits inflict 2 Bleed stacks for 4 s; hitting a Bleeding foe grants +6% crit damage per Bleed stack (cap +30%).
  - Minor: Deep Cut (Rạch Sâu). +4% crit chance.
  - Minor: Sickle Thin Blood (Máu Khó Đông). +10% status duration.

### 5. Hồi Câu (Returning Hook)
- **Small:** `attack_pct` +1.5 · `block_rating` +1.0
- **Stat notables:** Vòng Xoay (Spinning Ring): `attack_pct` +2.0, `evade_pct` +1.0 · Thu Câu (Draw Back): `block_rating` +2.5 · Nhất Kích Hồi Thủ (Backhand Riposte): `crit_damage_pct` +2.5
- **Effects:**
  - **Major: Backhand Hook Riposte (Hồi Câu Phản Trảm).** Every time you strip a buff or apply Hooked, immediately unleash a free hook slash (`c_trig` 0.45, once per 1.2 s).
  - Minor: Quick Recovery (Thu Thế Nhanh). +5% evade.
  - Minor: Chain the Swing (Nối Nhịp). Your arts fire +6% faster after a block for 3 s.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **All Weapons Bow to the Hook (Vạn Khí Quy Câu)** | keystone | Each time you strip a buff from the foe, gain +12% damage (up to 4 stacks) for 6 s and heal 2% max health | Your block rating cannot exceed 40 | Đoạt Binh |
| **Heaven-and-Earth Snaring Hook (Thiên La Địa Câu)** | keystone | Your hits ignore enemy evade while the foe has Hooked or 3+ Snared stacks | You cannot evade enemy attacks | Kéo Ảnh |
| **Blood-Moon Chain Sickle (Huyết Nguyệt Liên Câu)** | keystone | Every Bleed tick on a Hooked foe triggers a free sickle graze (`c_trig` 0.25, once per 1.0 s) | Your ward efficiency is reduced by 20% | Liêm Huyết |

## Rivalries & Synergies

- **Rival:** `ho_phach` (*Eternal Amber Preservation*) vs `cau_sickle` (*All Weapons Bow to the Hook*) — unstrippable buffs vs buff-stripping hook.
- **Synergies:** Strong counter to buff-stackers and high-evasion builds.

## World Trial

- **`ev_dao_trial_cau_sickle`** (`on_fight_end` at `ruin`, `forest`, `mountain`): A curved silver hook-blade wedged in mossy stone with broken iron links. Offers Glimpse (`cau_sickle`), Resonance (+1 tree point), Dao Slip (`cau_sickle`), or a quiet departure.
