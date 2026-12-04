# 151 · Khắc Ấn Đạo · *Linh Ấn Khắc Hồn* (Way of Engraved Seals)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_khat_seal`
> **Road:** Ngọc Ấn Lộ (`art_speed_pct` +2.0)
> **Theme stats:** `art_speed_pct`, `art_cost_pct`, `status_duration_pct`, `resist_pen_pct`, `stack_effect_pct`, `accuracy_pct`, `linh_luc_pct`, `talisman_power_pct`

## Build directions

1. **Five-Seal Detonation.** Carve 5 Rune Seal stacks across rapid art casts, then detonate them into a burst hit and Bound control.
2. **Lockdown & Qi Seal.** Chain Bound and Snared applications into Sealed Qi, then amplify art damage and resist penetration against sealed targets.
3. **Seal Circulation.** Sustain long engagements by restoring max linh lực whenever you apply statuses and reducing art costs.

## Facets

### 1. Lạc Ấn (Engraving Stroke)
- **Small:** `art_speed_pct` +1.5 · `accuracy_pct` +1.0
- **Stat notables:** Khắc Nét (Chisel Stroke): `art_speed_pct` +2.5 · Định Văn (Steady Glyph): `accuracy_pct` +2.5 · Bút Khắc (Carving Brush): `art_speed_pct` +1.5, `linh_luc_pct` +1.5
- **Effects:**
  - **Major: Cumulative Seal Carving (Khắc Phù Tích Ấn).** Each art you fire engraves 1 Rune Seal stack (cap 5); at 5 stacks, detonate them for a bonus burst hit (`c_trig` 0.55) and apply Bound for 2 s.
  - Minor: Swift Inscription (Nét Khắc Nhanh). +8% art speed.
  - Minor: Sharp Glyph Edge (Ấn Đường Sắc). +10% accuracy.

### 2. Tỏa Ấn (Binding Seal)
- **Small:** `status_duration_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Khóa Mạch (Lock the Vein): `status_duration_pct` +2.5 · Phá Kháng (Break Resistance): `resist_pen_pct` +2.5 · Ấn Trói (Binding Mark): `status_duration_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Ancient Binding Seal (Cấm Chế Cổ Ấn).** Whenever you apply Bound or Snared to a foe, also apply Sealed Qi for 2.5 s (once per 4 s).
  - Minor: Seal Tether (Dây Ấn Trói). Your hits apply 1 Snared stack for 3 s (once per 2 s).
  - Minor: Enduring Glyph (Giữ Ấn Lâu). +12% status duration.

### 3. Nổ Ấn (Seal Detonation)
- **Small:** `stack_effect_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Khắc Sâu (Deep Etch): `stack_effect_pct` +2.5 · Xuyên Ấn (Piercing Seal): `resist_pen_pct` +2.5 · Ấn Vỡ (Shatter Glyph): `stack_effect_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Seal Detonation Burst (Ấn Bạo Phá Trận).** Against foes afflicted with Bound or Sealed Qi, your arts deal +18% more damage and gain +15% resist penetration.
  - Minor: Aftershock Glyph (Dư Chấn Ấn). +10% resist penetration.
  - Minor: Ward-Breaking Seal (Phá Hộ Ấn). +12% bypass against ward shields.

### 4. Hoàn Ấn (Seal Circulation)
- **Small:** `art_cost_pct` +1.5 · `linh_luc_pct` +1.5
- **Stat notables:** Tiết Khí (Spare the Qi): `art_cost_pct` +2.5 · Ấn Tàng Khí (Seal Reservoir): `linh_luc_pct` +2.5 · Lưu Chuyển (Circulating Ink): `art_cost_pct` +1.5, `talisman_power_pct` +2.0
- **Effects:**
  - **Major: Seal Qi Return (Ấn Hoàn Linh Nguyên).** When you apply a status to a foe, restore 2% max linh lực (once per 2 s).
  - Minor: Frugal Spirit Ink (Mực Linh Tiết Kiệm). +6% art cost reduction.
  - Minor: Fine Talisman Carving (Khắc Bùa Tinh Xảo). +12% talisman crafting success.

### 5. Vạn Ấn (Myriad Seals)
- **Small:** `talisman_power_pct` +2.0 · `status_duration_pct` +1.0
- **Stat notables:** Bách Ấn Đồ (Hundred-Seal Scroll): `talisman_power_pct` +3.0 · Ấn Khí Trường Tồn (Lasting Seal Qi): `status_duration_pct` +2.0, `linh_luc_pct` +1.5 · Tế Khắc (Fine Engraving): `art_speed_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Chain of a Hundred Seals (Liên Hoàn Bách Ấn).** Your crits engrave 1 extra Rune Seal stack (once per 1.5 s) and apply 1 Eroded stack for 4 s.
  - Minor: Hidden Seal Ward (Thần Ấn Tàng Thân). +8% ward shield power.
  - Minor: Ancient Inscription (Ấn Ký Cổ). +10% stack effect.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Five Seals Become One (Ngũ Ấn Quy Nhất)** | keystone | When Cumulative Seal Carving detonates at 5 stacks, also apply 2 Sundered stacks for 4 s and restore 6% max linh lực | Art speed cannot exceed +40% from this Way | Lạc Ấn |
| **Heaven-and-Earth Seal (Thiên Địa Phong Ấn)** | keystone | Your Bound applications last +35% longer and reduce foe evasion by 15% while active | You deal 12% less basic attack damage | Tỏa Ấn |
| **Myriad Seals Detonate Together (Vạn Ấn Đồng Bạo)** | keystone | Every 3rd art you fire triggers an automatic seal pulse hit (`c_trig` 0.45) that ignores block | Art linh lực cost is increased by 10% | Nổ Ấn |

## Rivalries & Synergies

- **Rival:** `khat_seal` (*Five Seals Become One*) vs `ngam_chant` (*Ten Thousand Mantras Return*) — aggressive seal detonation vs serene mantra economy.
- **Synergies:** Pairs naturally with talisman, status-duration, and art-speed builds.

## World Trial

- **`ev_dao_trial_khat_seal`** (`on_discover` at `ruin`, `sect`, `shrine`): A black jade stele carved with five tiers of glowing rune seals. Offers Glimpse (`khat_seal`), Resonance (+1 tree point), Dao Slip (`khat_seal`), or a quiet departure.
