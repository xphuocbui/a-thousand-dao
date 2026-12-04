# 149 · Điêu Khắc Đạo · *Nhất Đao Tạc Ngọc* (Way of Living Sculpture)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_dieu_carve`
> **Road:** Điêu Ngọc Lộ (`pierce_pct` +2.0)
> **Theme stats:** `pierce_pct`, `resist_pen_pct`, `defense_pct`, `attack_pct`, `body_shield_pct`, `block_rating`, `khi_huyet_pct`, `accuracy_pct`

## Build directions

1. **Chiseling Erosion.** Stack up to 5 Eroded layers on the foe with every hit, scaling +4% more damage per stack while stripping their defenses.
2. **Living Stone Poise.** Combine +22% defense, unmoved stance, and block-triggered ward shields to stand firm against heavy hitters.
3. **Idol-Shattering Pierce.** Pair +30% ward bypass and Rift stacks to crack shielded tanks wide open.

## Facets

### 1. Khắc Giáp (Chisel the Armor)
- **Small:** `pierce_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Đục Đá (Chisel Stone): `pierce_pct` +2.5 · Tước Giáp (Strip the Plate): `resist_pen_pct` +2.5 · Khắc Sâu (Deep Carving): `attack_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Armor-Chiseling Blow (Đao Khắc Vỡ Giáp).** Your hits apply 1 Eroded stack to the foe for 4 s (once per 1.2 s).
  - Minor: Keen Chisel (Mũi Đục Sắc). +10% armor penetration.
  - Minor: Trim the Edge (Gọt Góc). +8% pierce.

### 2. Tĩnh Thạch (Stone Poise)
- **Small:** `defense_pct` +1.5 · `body_shield_pct` +1.5
- **Stat notables:** Thạch Thân (Stone Body): `defense_pct` +2.5 · Ngọc Giáp (Jade Shell): `body_shield_pct` +2.5 · Bất Động Tượng (Unmoved Statue): `block_rating` +2.0, `defense_pct` +1.5
- **Effects:**
  - **Major: Living Stone Poise (Ngọc Thạch Hộ Thân).** Gain +14% defense and +10% body shield; you cannot be pushed out of stance.
  - Minor: Monolith (Đá Tảng). +10% defense.
  - Minor: Jade Glaze (Lớp Ngọc Mỏng). +10% block rating.

### 3. Tiêu Ngọc (Jade Refinement)
- **Small:** `accuracy_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Chuốt Ngọc (Polish Jade): `accuracy_pct` +2.5 · Tinh Công (Fine Craft): `attack_pct` +2.5 · Đường Nét Sắc (Clean Line): `pierce_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Carve Jade to Form (Tạc Ngọc Thành Hình).** Every 3rd hit deals +18% damage and ignores block.
  - Minor: Fine Hone (Mài Giũa). +10% accuracy.
  - Minor: Select Raw Jade (Chọn Phôi Ngọc). During artifact refining, carving precision grants +10% grade-up chance.

### 4. Hình Tượng (Living Form)
- **Small:** `khi_huyet_pct` +1.5 · `block_rating` +1.5
- **Stat notables:** Tượng Vững (Steady Statue): `khi_huyet_pct` +2.5 · Chắn Đòn (Stone Guard): `block_rating` +2.5 · Kiên Cố (Solid Frame): `defense_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Stone Statue Recoil (Thạch Tượng Phản Chấn).** When you block an attack, apply 1 Eroded stack to the attacker and gain a 4% max health ward shield (once per 2 s).
  - Minor: Stone Core (Cốt Đá). +10% max health.
  - Minor: Still Form (Tĩnh Khí). +10% status resistance while shielded.

### 5. Phá Tượng (Shatter the Idol)
- **Small:** `resist_pen_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Nứt Vỏ (Crack the Shell): `resist_pen_pct` +2.5 · Đập Tượng (Break the Idol): `attack_pct` +2.5 · Xuyên Đá (Pierce the Stone): `pierce_pct` +2.0, `attack_pct` +1.5
- **Effects:**
  - **Major: Ward-Cracking Chisel (Toái Thạch Xuyên Tráo).** Your hits gain +20% ward bypass and apply 1 Rift stack for 3 s (once per 1.5 s).
  - Minor: Carve the Seam (Tìm Vết Nứt). +12% ward bypass.
  - Minor: Heavy Mallet (Đòn Nặng). +8% attack.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **One Chisel, One Form (Nhất Đao Nhất Tượng)** | keystone | Every hit applies 1 Eroded stack (cap 5, 4 s) and deals +4% more damage per Eroded stack on the foe | Evade is reduced by 15% | Khắc Giáp |
| **Unmoved Living Stone (Bàn Thạch Bất Di)** | keystone | Gain +22% defense and +15% body shield; while you have a shield, gain +25% status resistance | Art speed is reduced by 10% | Tĩnh Thạch |
| **Shatter Jade, Break the Idol (Toái Ngọc Phá Tượng)** | keystone | Your hits gain +30% ward bypass and deal +20% more damage against shielded foes | Healing from pills and arts is reduced by 20% | Phá Tượng |

## Rivalries & Synergies

- **Rival:** `tra` (*Bitterness Ends, Sweetness Comes*) and `ba_hi` (*Hundred-Faced Stage Mask*) vs `dieu_carve` (*One Chisel, One Form*) — unmoving stone carving vs patient tea restoration and evasive masks.
- **Synergies:** Pairs naturally with block-tank, ward-piercing, and armor-shredding builds.

## World Trial

- **`ev_dao_trial_dieu_carve`** (`on_secret_realm` at `secret_realm`, `ruin`, `mountain`): A half-carved white-jade statue standing in a stone chamber with iron-crystal chisels at its base. Offers Glimpse (`dieu_carve`), Resonance (+1 tree point), Dao Slip (`dieu_carve`), or a quiet departure.
