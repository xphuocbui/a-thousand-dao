# 113 · Mặc Đạo · *Lạc Bút Sinh Linh* (Way of Ink & Script)

> **Category:** `craft` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_mac_ink`
> **Road:** Thanh Mặc Lộ (`talisman_ink_pct` +2.0)
> **Theme stats:** `talisman_ink_pct`, `talisman_power_pct`, `talisman_success`, `art_speed_pct`, `status_duration_pct`, `accuracy_pct`, `linh_luc_pct`, `stack_duration_pct`

## Build directions

1. **Ink-Wash Binding.** Extend status and stack durations while chaining arts that Snare and Bind evasive foes.
2. **Living Talisman Script.** Accelerate talisman resolution and stack art speed on every cast.
3. **Wild Cursive Torrent.** Reduce art linh lực costs and unleash bonus sweeping brush hits every third cast.

## Facets

### 1. Khai Bút (First Brushstroke)
- **Small:** `art_speed_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Lạc Bút (Drop the Brush): `art_speed_pct` +2.5 · Điểm Nhãn (Dot the Eye): `accuracy_pct` +2.5 · Thanh Tốc (Swift Stroke): `art_speed_pct` +1.5, `linh_luc_pct` +1.5
- **Effects:**
  - **Major: Calligraphy Opening Stroke (Khai Bút Thành Trận).** At fight start, gain +25% art speed for 6 s and apply 1 Snared stack to the foe.
  - Minor: Sharp Stroke (Nét Sắc). +10% accuracy.
  - Minor: Flick of Ink (Vẩy Mực). +8% art speed.

### 2. Mặc Trận (Ink Binding)
- **Small:** `status_duration_pct` +1.5 · `stack_duration_pct` +1.5
- **Stat notables:** Mực Khóa (Ink Lock): `status_duration_pct` +2.5 · Lưu Hồn Nét (Lingering Stroke): `stack_duration_pct` +2.5 · Vòng Mực (Ink Circle): `status_duration_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Ink-Wash Entanglement (Thủy Mặc Triền Thân).** When you fire an art, apply 1 Snared stack to the foe for 4 s (once per 2 s); deal +12% more damage to Snared or Bound foes.
  - Minor: Dense Ink (Mực Đậm). +12% debuff duration.
  - Minor: Drawn-Out Stroke (Nét Kéo Dài). +10% stack duration.

### 3. Phù Lục (Talisman Script)
- **Small:** `talisman_ink_pct` +1.5 · `talisman_power_pct` +1.5
- **Stat notables:** Chu Sa Mặc (Vermilion Ink): `talisman_ink_pct` +2.5 · Linh Phù (Spirit Talisman): `talisman_power_pct` +2.5 · Thư Phù (Inscribe Sigil): `talisman_ink_pct` +1.5, `talisman_success` +1.5
- **Effects:**
  - **Major: Spirit-Ink Talisman (Linh Mặc Thư Phù).** Talismans resolve faster and firing an art grants +10% art speed for 4 s (stacks up to 3 times).
  - Minor: Calligraphy Ink Economy (Tiết Mực). +12% talisman ink efficiency.
  - Minor: Sigil Craft (Vẽ Bùa). +10% talisman power.

### 4. Thảo Thư (Cursive Torrent)
- **Small:** `linh_luc_pct` +1.5 · `art_speed_pct` +1.5
- **Stat notables:** Long Xà Bút (Dragon-Serpent Brush): `art_speed_pct` +2.5 · Mực Hải (Ocean of Ink): `linh_luc_pct` +2.5 · Cuồng Thảo (Wild Cursive): `linh_luc_pct` +1.5, `status_duration_pct` +1.5
- **Effects:**
  - **Major: Wild Cursive Brush (Cuồng Thảo Phi Bút).** Every 3 arts you fire grant a free brush micro-hit (`c_trig` 0.4) and restore 4% max linh lực.
  - Minor: Overflowing Inkwell (Mực Tràn). +8% max linh lực.
  - Minor: Flying Stroke (Nét Bay). +10% opening haste.

### 5. Tích Mặc (Ink Reservoir)
- **Small:** `talisman_success` +1.5 · `talisman_ink_pct` +1.5
- **Stat notables:** Mài Mực (Grind the Inkstick): `talisman_success` +2.5 · Giữ Nét (Preserve the Script): `talisman_ink_pct` +2.5 · Trầm Hương Mặc (Agarwood Ink): `talisman_success` +1.5, `linh_luc_pct` +1.5
- **Effects:**
  - **Major: Inkwell Depth (Tích Mặc Thành Uyên).** Art linh lực costs are reduced by 10% and crits restore 2% max linh lực (once per 1.5 s).
  - Minor: Steady Brushhand (Vững Tay Bút). +10% talisman crafting success.
  - Minor: Soak the Parchment (Thấm Giấy). +10% status application chance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Nine-Fold Ink Binding (Mặc Tỏa Cửu U)** | keystone | Your arts apply Bound for 2 s (once per 6 s) and +25% status duration | Your basic speed is reduced by 10% | Mặc Trận |
| **Vermilion-Ink Living Talisman (Chu Sa Thanh Mặc Phù)** | keystone | Talismans cast rapidly; each art fired grants +10% damage more for 5 s (stacks up to 3 times) | Your defense is reduced by 10% | Phù Lục |
| **Wild Cursive Unbound (Cuồng Thảo Độc Bộ)** | keystone | Every 3rd art costs 30% less linh lực and looses a sweeping ink strike (`c_trig` 0.5) | Your max health is reduced by 12% | Thảo Thư |

## Rivalries & Synergies

- **Rival:** `dinh_tripod` (*Nine Tripods Anchor the Realm*) vs `mac_ink` (*Wild Cursive Unbound*) — heavy bronze stillness against swift cursive torrent.
- **Synergies:** Synergizes with talisman-crafting and art-spam builds.

## World Trial

- **`ev_dao_trial_mac_ink`** (`on_discover` at `sect`, `ruin`, `market`): A dried pine-soot inkstone beside an unfinished cursive scroll. Offers Glimpse (`mac_ink`), Resonance (+1 tree point), Dao Slip (`mac_ink`), or a quiet departure.
