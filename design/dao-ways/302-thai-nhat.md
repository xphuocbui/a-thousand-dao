# 302 · Thái Nhất Đạo · *Thái Nhất Hợp Đạo* (Way of the Supreme One)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_thai_nhat`
> **Road:** Thái Nhất Lộ (`dao_tam` +2.0)
> **Theme stats:** `dao_tam`, `attack_pct`, `defense_pct`, `resist_pct`, `art_speed_pct`, `crit_chance_pct`, `ward_efficiency_pct`, `linh_luc_pct`, `ngo_tinh`

## Build directions

1. **Unified Harmony.** Every 3 s, gain 1 Harmony stack (cap 6); each stack grants +2.5% attack, +2.5% defense, and +2% all resistances.
2. **Five-Phase Cycle.** When you fire an art, gain 1 Fire or Water buff stack (alternating via pulse, once per 3 s) and restore 2% max linh lực.
3. **Universal Fluency.** At 4 or more Harmony stacks, your hits and arts gain +12% armor penetration and +10% art speed.

## Facets

### 1. Nhất Thể Hòa (Unified Harmony)
- **Small:** `attack_pct` +1.5 · `defense_pct` +2.0
- **Stat notables:** Công Thủ Song Toàn (Offence and Defence as One): `attack_pct` +2.0, `defense_pct` +2.0 · Đạo Tâm Vững (Steady Dao Heart): `dao_tam` +2.5 · Hài Hòa Khí Tượng (Balanced Aura): `resist_pct` +2.0, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Thái Nhất Quy Tông (All Paths Return to the One).** Every 3 s, gain 1 Harmony stack (cap 6); each stack grants +2.5% attack, +2.5% defense, and +2% all resistances.
  - Minor: Tâm Chính (Centered Heart). +8% attack and +8% defense.
  - Minor: Đạo Tâm Tròn Đầy (Whole Dao Heart). +10 dao tâm.

### 2. Ngũ Hành Tuần (Five-Phase Cycle)
- **Small:** `resist_pct` +2.0 · `linh_luc_pct` +1.5
- **Stat notables:** Khí Tương Sinh (Mutual Generation): `linh_luc_pct` +2.5 · Ngũ Khí Hộ Thân (Five-Phase Guard): `resist_pct` +2.5 · Thuận Vận (Smooth Cycle): `art_speed_pct` +2.0, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Ngũ Khí Triều Nguyên (Five Phases Salute the Origin).** When you fire an art, gain 1 Fire or Water buff stack (alternating via pulse, once per 3 s) and restore 2% max linh lực.
  - Minor: Khí Hải Hài Hòa (Balanced Qi Sea). +10% max linh lực.
  - Minor: Ngũ Hành Đều Đặn (Even Five Phases). +8% all resistances.

### 3. Vạn Pháp Thông (Universal Fluency)
- **Small:** `art_speed_pct` +2.0 · `crit_chance_pct` +1.5
- **Stat notables:** Thông Suốt Pháp Môn (Fluent in All Arts): `art_speed_pct` +2.5 · Đánh Đúng Điểm (True Strike): `crit_chance_pct` +2.0 · Hợp Nhịp Công Kích (Unified Tempo): `attack_pct` +2.0, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Vạn Pháp Thông Dung (All Laws Harmonized).** At 4 or more Harmony stacks, your hits and arts gain +12% armor penetration and +10% art speed.
  - Minor: Mạch Thông (Clear Channels). +8% art speed.
  - Minor: Ánh Nhìn Sáng (Primal-One Gaze). +5% crit chance.

### 4. Thái Nhất Bảo (Supreme Safeguard)
- **Small:** `ward_efficiency_pct` +2.0 · `defense_pct` +1.5
- **Stat notables:** Tráo Thái Nhất (Supreme Canopy): `ward_efficiency_pct` +2.5 · Giữ Thế Cân Bằng (Hold the Balance): `defense_pct` +2.5 · Không Thiên Lệch (Impartial Guard): `resist_pct` +2.0, `dao_tam` +1.5
- **Effects:**
  - **Major: Thái Nhất Hộ Chân (Supreme One True Guard).** Every 6 s, gain a 4% max-health shield for 4 s and cleanse 1 debuff if you hold 3 or more Harmony stacks.
  - Minor: Hộ Tráo Tròn (Round Ward). +10% ward efficiency.
  - Minor: Tâm Không Động (Unmoved Center). +8% defense.

### 5. Đại Đạo Chí Giản (Simplicity of the Great Dao)
- **Small:** `dao_tam` +2.0 · `attack_pct` +1.5
- **Stat notables:** Ít Mà Tinh (Less Yet Pure): `dao_tam` +2.5 · Một Đường Thẳng (Straight Path): `attack_pct` +2.5 · Ngộ Đạo Tự Nhiên (Effortless Insight): `ngo_tinh` +2.5
- **Effects:**
  - **Major: Đại Đạo Quy Giản (Great Dao Returns to Simplicity).** Start every fight with 3 Harmony stacks; at 6 stacks, deal +15% more damage and heal 1.5% max health every 4 s.
  - Minor: Chí Giản (Pure Simplicity). +10% attack.
  - Minor: Tĩnh Ngộ Thái Nhất (Quiet Supreme Insight). +4% cultivation speed.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Thái Nhất Hỗn Thành (Supreme One Complete Synthesis)** | keystone | Harmony stack cap increases to 10; at 10 stacks, gain +15% crit chance, +15% ward efficiency, and +15% soul resistance. | You cannot stack any single stat modifier from this Way past 10 Harmony stacks | Nhất Thể Hòa |
| **Nhất Lý Thông Vạn Pháp (One Principle Pierces Ten Thousand Laws)** | keystone | Every 4th hit or art triggers a balanced Dao pulse (c_trig 0.4, once per 1.5 s) that ignores 25% of foe resistances. | Your max health is reduced by 10% | Vạn Pháp Thông |
| **Thái Nhất Vô Ngại (Unobstructed Supreme One)** | keystone | At 6 or more Harmony stacks, you are immune to Sealed Meridian and Silence and gain +10% damage dampening. | Your healing taken is reduced by 15% | Đại Đạo Chí Giản |

## Rivalries & Synergies

- **Rival:** `nhat_khi` (*True Art of the Triple Breath*) vs `thai_nhat` (*Supreme One Complete Synthesis*).
- **Synergies:** Synthesize balanced offence, defence, and sustain across all facets into an all-around powerhouse.

## World Trial

- **`ev_dao_trial_thai_nhat`** (`on_tribulation_end` at `sect`, `mountain`, `ruin`): Bàn Đá Thái Nhất ngũ hành quy tông. Offers Glimpse (`thai_nhat`), Resonance (+1 tree point), Dao Slip (`thai_nhat`), or a quiet departure.
