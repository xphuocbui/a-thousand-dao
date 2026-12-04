# 203 · Song Hành Đạo · *Song Ảnh Đồng Hành* (Way of the Twin Path)

> **Category:** `companion` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_song_hanh`
> **Road:** Song Hành Lộ (`companion_power_pct` +2.0)
> **Theme stats:** `companion_power_pct`, `companion_speed_pct`, `companion_health_pct`, `taming_chance`, `attack_pct`, `defense_pct`, `evade_pct`, `co_duyen_pct`

## Build directions

1. **Alternating Choreography.** Alternate basic hits and art casts with *Synchronized Stride* and *Call and Echo* to keep both cultivator and companion perpetually empowered.
2. **Coordinated Convergence.** Trigger *Twin-Blade Convergence* and *Twin Shadows, One Strike* for free companion-assisted strikes that apply Exposed and Off-Guard.
3. **Shared Survival.** Protect each other through *Mutual Shelter*, *Heart-Linked Vitality*, and *Walking Life and Death Together*.

## Facets

### 1. Đồng Bộ (Shared Stride)
- **Small:** `companion_power_pct` +1.5 · `companion_speed_pct` +1.5
- **Stat notables:** Đồng Tốc (Matched Pace): `companion_speed_pct` +2.5 · Đồng Lực (Shared Might): `companion_power_pct` +2.5 · Song Dực (Twin Wings): `companion_speed_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Synchronized Stride (Song Hành Đồng Bộ).** When you fire an art, your companion gains +20% speed and +15% power for 4 s.
  - Minor: Even Step (Bước Đều). +10% companion speed.
  - Minor: Shoulder to Shoulder (Sánh Vai). +10% companion power.

### 2. Hô Ứng (Call and Response)
- **Small:** `attack_pct` +1.5 · `companion_power_pct` +1.0
- **Stat notables:** Khởi Xướng (Lead Note): `attack_pct` +2.5 · Hòa Đáp (Echo Note): `companion_power_pct` +2.5 · Song Hưởng (Dual Resonance): `attack_pct` +1.5, `companion_speed_pct` +1.5
- **Effects:**
  - **Major: Call and Echo (Nhất Xướng Nhất Họa).** Every 3 hits you land empower companion power by +15% for 4 s; firing an art grants you +12% damage for 3 s.
  - Minor: Answer the Beat (Đáp Nhịp). +8% damage.
  - Minor: Quick Accord (Nhạy Ý). +10% spirit beast taming chance.

### 3. Che Chở (Mutual Shelter)
- **Small:** `defense_pct` +1.5 · `companion_health_pct` +1.5
- **Stat notables:** Hộ Thú (Guard the Beast): `companion_health_pct` +2.5 · Hộ Chủ (Guard the Master): `defense_pct` +2.5 · Liên Giáp (Shared Scales): `defense_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Mutual Shelter (Tương Y Vi Mệnh).** When you are hit, gain a 4% max health shield (once per 4 s) and +15% companion power for 3 s.
  - Minor: Hardy Companion (Thân Thú Bền). +12% companion power.
  - Minor: Yield the Step (Lùi Bước Nhường Nhau). +6% evade.

### 4. Hợp Kích (Synchronized Strike)
- **Small:** `companion_power_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Song Kích (Twin Blow): `attack_pct` +2.5 · Thú Trảo (Beast Fang): `companion_power_pct` +2.5 · Kẹp Đánh (Pincer Strike): `companion_speed_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Twin-Blade Convergence (Song Đao Hợp Bích).** On fight start and every 6 s, summon a synchronized strike (`c_trig` 0.5) and apply 1 Exposed stack.
  - Minor: Set the Flank (Mở Thế). Your crits apply 1 Off-Guard stack for 3 s (once per 3 s).
  - Minor: United Force (Đồng Tâm Hiệp Lực). +10% companion power.

### 5. Tâm Giao (Bonded Spirit)
- **Small:** `co_duyen_pct` +1.5 · `companion_health_pct` +1.0
- **Stat notables:** Linh Tê Nhất Điểm (Heart-to-Heart): `co_duyen_pct` +2.0 · Sinh Khí Tương Thông (Shared Vitality): `companion_health_pct` +2.5 · Đồng Duyên (Kindred Bond): `taming_chance` +2.0
- **Effects:**
  - **Major: Heart-Linked Vitality (Tâm Ý Tương Thông).** Every 5 s, heal yourself for 2.5% max health and grant +10% companion speed for 4 s.
  - Minor: Sympathy (Cảm Ứng). +10% healing received.
  - Minor: Lucky Encounter (Duyên Lành). +8% fortuitous encounter chance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Twin Shadows, One Strike (Song Ảnh Đồng Quy)** | keystone | Every art you fire triggers an immediate free companion-assisted strike (`c_trig` 0.55, once per 1.5 s) | Solo attack without companion reduced by 15% | Đồng Bộ |
| **One Call, Immediate Echo (Nhất Hô Bách Ứng)** | keystone | Companion speed and power both increase by +35% and alternating hits grant +4% stacking damage (cap 6) | Your own art speed is reduced by 10% | Hô Ứng |
| **Walking Life and Death Together (Sinh Tử Song Hành)** | keystone | Once per fight, your companion's bond shields you from defeat with 18% max health and a 15% shield for 5 s | Your personal ward efficiency is reduced by 15% | Hợp Kích |

## Rivalries & Synergies

- **Rival:** `song_hanh` (*Twin Shadows, One Strike*) vs `chuyen_hoa` (*Five-Qi Generating Seal*) — dual-actor choreography vs solo elemental cycle.
- **Synergies:** Pairs naturally with `lien_hoan` (frequent art casts) and `doan_tuyet` (layered death-refusal).

## World Trial

- **`ev_dao_trial_song_hanh`** (`on_discover` at `wild`, `herb_valley`, `village`): Two parallel trails of footprints beside a quiet stream—one cultivator, one spirit beast—matching stride as one. Offers Glimpse (`song_hanh`), Resonance (+1 tree point), Dao Slip (`song_hanh`), or a quiet departure.
