# 188 · Vạn Pháp Đạo · *Vạn Pháp Quy Nhất* (Way of Myriad Methods)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_van_phap`
> **Road:** Vạn Pháp Lộ (`element_affinity_pct` +2.0)
> **Theme stats:** `element_affinity_pct`, `art_speed_pct`, `accuracy_pct`, `stack_effect_pct`, `stack_duration_pct`, `resist_pen_pct`, `attack_pct`, `ngo_tinh`

## Build directions

1. **Myriad-Layer Scaling.** Fire arts continuously to build up to 8 Myriad stacks (+4% damage and +3% resistance penetration each).
2. **Five-Phase Alternation.** Generate rotating Fire, Water, and Wood buffs while amplifying stack effect and stack duration.
3. **Counter-Method Reflex.** React whenever the enemy casts an art with damage, accuracy, evade, and art-speed windows.

## Facets

### 1. Đa Nghệ (Versatility)
- **Small:** `art_speed_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Chuyển Chiêu Nhanh (Quick Switch): `art_speed_pct` +2.5 · Bách Phát Bách Trúng (Unerring Method): `accuracy_pct` +2.5 · Linh Hoạt (Nimble Hand): `art_speed_pct` +1.5, `element_affinity_pct` +1.5
- **Effects:**
  - **Major: Versatile Cadence (Bách Biến Xuất Chiêu).** +12% art speed and +12% accuracy.
  - Minor: Broad Familiarity (Thuần Thục Nhiều Môn). +8% art speed.
  - Minor: Precise Execution (Chuẩn Xác). +10% accuracy.

### 2. Chuyển Hóa (Elemental Shift)
- **Small:** `element_affinity_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Ngũ Hành Giao Thoa (Five-Phase Weave): `element_affinity_pct` +2.5 · Xuyên Kháng Biến Hóa (Shifting Pierce): `resist_pen_pct` +2.5 · Hòa Hợp Âm Dương (Balanced Shift): `element_affinity_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Elemental Alternation (Ngũ Hành Tương Sinh).** Every 2 arts fired, gain 1 random elemental buff stack (Fire, Water, or Wood) for 5 s.
  - Minor: Phase Insight (Thấu Hiểu Ngũ Hành). +10% element affinity.
  - Minor: Change Stance (Đổi Thế). +8% resistance penetration.

### 3. Tích Lũy (Layered Mastery)
- **Small:** `stack_effect_pct` +1.5 · `stack_duration_pct` +1.5
- **Stat notables:** Tầng Lớp Sâu (Deep Layers): `stack_effect_pct` +2.5 · Dư Âm Dài (Long Layers): `stack_duration_pct` +2.5 · Tích Tụ Pháp Tắc (Law Accumulation): `stack_effect_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Layered Method Mastery (Tích Tầng Nhập Đạo).** +15% stack effect and +15% stack duration.
  - Minor: Reinforced Stacks (Gia Cố Tầng Khí). +10% stack effect.
  - Minor: Sustained Stacks (Kéo Dài Tầng Khí). +12% stack duration.

### 4. Phá Chiêu (Counter-Method)
- **Small:** `accuracy_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Đọc Chiêu (Read the Form): `accuracy_pct` +2.5 · Phá Giải (Dispel Method): `resist_pen_pct` +2.5 · Ứng Biến (Adapt): `art_speed_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Read and Counter (Kiến Chiêu Phá Chiêu).** When the foe fires an art, gain +12% damage and +10% accuracy for 3 s (once per 3 s).
  - Minor: Expose the Gap (Nhìn Thấu Sơ Hở). +8% pierce.
  - Minor: Quick Comprehension (Ngộ Tính Thông Minh). +3 comprehension (ngộ tính).

### 5. Quy Nhất (Myriad into One)
- **Small:** `attack_pct` +1.5 · `element_affinity_pct` +1.5
- **Stat notables:** Hội Tụ (Convergence): `attack_pct` +2.5 · Tinh Hoa (Distilled Essence): `element_affinity_pct` +2.5 · Độc Nhất (Singular Focus): `attack_pct` +1.5, `stack_effect_pct` +1.5
- **Effects:**
  - **Major: Ten-Thousand Streams Converge (Vạn Lưu Quy Hải).** Each art fired grants 1 Convergence stack (cap 5, +3% damage each); at 5 stacks, consume them to deal +25% damage on your next art.
  - Minor: Merged Current (Hợp Lưu). +8% attack.
  - Minor: Broad Study (Học Nhanh Hiểu Rộng). +10% technique learning speed.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Myriad-Layer Mastery (Vạn Pháp Quy Tông)** | keystone | Each art fired grants 1 Myriad stack (cap 8, +4% damage and +3% resistance penetration each) | Basic attack speed is reduced by 15% | Tích Lũy |
| **Five-Phase Alternation (Ngũ Hành Luân Chuyển)** | keystone | Every 3 arts fired, gain 1 stack each of Fire, Water, and Wood buffs for 6 s | Block rating is reduced by 15 | Chuyển Hóa |
| **Mirror of Ten Thousand Arts (Chiếu Kiến Vạn Pháp)** | keystone | When the foe fires an art, gain +20% evade and +15% art speed for 3 s (once per 4 s) | Max health is reduced by 12% | Phá Chiêu |

## Rivalries & Synergies

- **Rival:** `van_phap` (*Myriad-Layer Mastery*) vs `than_thong` (*Sovereign Miraculous Seal*) — myriad alternating methods vs singular supreme art.
- **Synergies:** Pairs naturally with multi-elemental technique loadouts and `kinh_mach` art-speed cycling.

## World Trial

- **`ev_dao_trial_van_phap`** (`on_discover` at `sect`, `library`, `ruin`): Five rotating jade rings projecting shifting technique forms in an old scripture pavilion. Offers Glimpse (`van_phap`), Resonance (+1 tree point), Dao Slip (`van_phap`), or a neat departure.
