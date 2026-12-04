# 235 · Văn Đạo · *Hạo Nhiên Văn Khí* (Way of Living Literature)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_van_chu`
> **Road:** Văn Chương Lộ (`art_speed_pct` +2.0)
> **Theme stats:** `art_speed_pct`, `art_cost_pct`, `ngo_tinh`, `tam_ma_resist_pct`, `dao_tam`, `than_thuc_pct`, `resist_pen_pct`, `status_resist_pct`

## Build directions

1. **Righteous Purge.** Open with multi-debuff cleanses, high `tam_ma` resistance, and periodic cleansing pulses while dealing +20% damage to debuffed foes.
2. **Brush-Stroke Refutation.** Fire rapid arts that strip enemy buffs, apply Exposed and Silence, and disrupt enemy linh lực flow.
3. **Ten-Thousand-Scroll Tempo.** Stack art speed and cost reduction while refunding linh lực on every art cast.

## Facets

### 1. Chính Khí (Righteous Prose)
- **Small:** `status_resist_pct` +1.5 · `tam_ma_resist_pct` +1.5
- **Stat notables:** Hạo Nhiên (Vast Righteousness): `status_resist_pct` +2.5 · Tĩnh Tâm (Unclouded Heart): `tam_ma_resist_pct` +2.5 · Đạo Tâm (Scholar Resolve): `dao_tam` +2.0, `status_resist_pct` +1.0
- **Effects:**
  - **Major: Luminous Essay (Hạo Nhiên Chính Văn).** At fight start, cleanse 2 debuffs and gain +18% status resistance for 8 s.
  - Minor: Clear Mind (Minh Tâm Tĩnh Ý). +15% tâm ma resistance.
  - Minor: Scholar's Poise (Phong Thái Nho Sinh). +10% status resistance.

### 2. Bút Kiếm (Brush-Stroke Arts)
- **Small:** `art_speed_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Tật Bút (Swift Stroke): `art_speed_pct` +2.5 · Phá Ngụy (Pierce Falsehood): `resist_pen_pct` +2.5 · Mặc Kiếm (Ink Blade): `art_speed_pct` +1.5, `than_thuc_pct` +1.5
- **Effects:**
  - **Major: Ink-Light Refutation (Bút Quang Bác Ngụy).** When you fire an art, strip 1 buff from the foe and apply 1 Exposed stack for 4 s (once per 2.5 s).
  - Minor: Swift Brush (Bút Nhanh). +10% art speed.
  - Minor: Keen Gloss (Chú Giải Sắc). +10% resistance penetration.

### 3. Minh Biện (Lucid Debate)
- **Small:** `art_cost_pct` +1.5 · `than_thuc_pct` +1.5
- **Stat notables:** Tiết Mặc (Measured Ink): `art_cost_pct` +2.5 · Minh Thần (Lucid Spirit): `than_thuc_pct` +2.5 · Chính Ngôn (Rectified Word): `art_speed_pct` +1.5, `art_cost_pct` +1.5
- **Effects:**
  - **Major: Word of Rectification (Chính Danh Định Ngôn).** When the foe fires an art, apply 1 Qi Disruption stack for 4 s (once per 3 s).
  - Minor: Measured Verse (Thi Tứ Điều Độ). -10% art cost.
  - Minor: Lucid Margin (Lề Sách Sáng). +10% accuracy.

### 4. Tu Thiện (Cultivated Letters)
- **Small:** `art_speed_pct` +1.5 · `ngo_tinh` +1.0
- **Stat notables:** Bác Học (Wide Learning): `ngo_tinh` +2.0 · Văn Mạch (Living Pulse): `art_speed_pct` +2.5 · Tĩnh Tự (Calm Script): `art_cost_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Living Chapter (Hoạt Văn Chương).** Every 4 pulses, gain +12% art speed and +10% damage for 4 s.
  - Minor: Wide Reading (Đọc Rộng Hiểu Sâu). +6% cultivation speed.
  - Minor: Calm Calligraphy (Tịnh Bút). +10% max linh lực.

### 5. Thiên Văn (Celestial Script)
- **Small:** `than_thuc_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Thiên Thư (Heavenly Script): `than_thuc_pct` +2.5 · Ngộ Đạo (Bright Insight): `ngo_tinh` +1.5, `dao_tam` +1.5 · Văn Quang (Script Radiance): `art_speed_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Radiant Canon (Thiên Văn Chiếu Diệu).** Every 2 arts you fire, gain +18% soul resistance and +15% damage for 5 s.
  - Minor: Pure Ink (Mực Tịnh). +10% soul resistance.
  - Minor: Bright Lamp (Đèn Sáng). +10% thần thức.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ode of Unstained Righteousness (Hạo Nhiên Chính Khí Ca)** | keystone | Cleanse 1 debuff every 3 pulses; +35% status resistance and +20% damage against debuffed foes | Evade is reduced by 15% | Chính Khí |
| **One Word Shatters Falsehood (Nhất Tự Phá Vọng)** | keystone | When you fire an art, strip 2 buffs from the foe and apply 1 Silence stack for 2 s (once per 4 s) | Basic speed is reduced by 12% | Bút Kiếm |
| **Ten-Thousand-Scroll Illumination (Vạn Quyển Chiếu Minh)** | keystone | +25% art speed and -15% art cost; every art you fire restores 4% max linh lực | Max health is reduced by 15% | Minh Biện |

## Rivalries & Synergies

- **Rival:** `van_chu` (*One Word Shatters Falsehood*) vs `lu_ban` (*Qi-Overspend Detonator*) — silencing scholar's refutation vs mechanical trap-punishment.
- **Synergies:** Strong counter to buff-heavy and curse/tâm ma builds; pairs well with high-`ngo_tinh` arts setups.

## World Trial

- **`ev_dao_trial_van_chu`** (`on_discover` at `sect`, `ruin`, `market`): An unfaded yellow silk scroll radiating gentle scholar's prose. Offers Glimpse (`van_chu`), Resonance (+1 tree point), Dao Slip (`van_chu`), or a quiet departure.
