# 199 · Đoạn Tuyệt Đạo · *Tuyệt Cảnh Phản Sinh* (Way of Desperate Extremity)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_doan_tuyet`
> **Road:** Tuyệt Cảnh Lộ (`attack_pct` +2.0)
> **Theme stats:** `attack_pct`, `crit_chance_pct`, `crit_damage_pct`, `defense_pct`, `healing_taken_pct`, `evade_pct`, `dao_tam`, `resist_pct`

## Build directions

1. **Critical-Threshold Reversal.** Hover below 35% health to unlock guaranteed crits, massive damage multipliers, and emergency counter-hits.
2. **Death-Defying Clutch.** Pair *Unyielding Battle Spirit* and *Undying Extremity* to refuse defeat, become untargetable, and turn fatal blows into a lethal counterattack window.
3. **Blood-Burn Burst.** Burn small slices of current health on art casts via *Blood-Burn Gamble* and *Soul-Burn Shatters Heaven* to force explosive burst damage.

## Facets

### 1. Tuyệt Cảnh (Brink of Ruin)
- **Small:** `attack_pct` +1.5 · `crit_chance_pct` +1.0
- **Stat notables:** Sát Niệm Bộc Phát (Edge of Ruin): `attack_pct` +2.5 · Huyết Nhãn (Crimson Focus): `crit_chance_pct` +2.0 · Liều Mệnh (All-In Strike): `attack_pct` +1.5, `crit_damage_pct` +1.5
- **Effects:**
  - **Major: Brink-of-Ruin Surge (Tuyệt Cảnh Cuồng Lan).** While below 35% health, deal +28% more damage and gain +15% crit chance.
  - Minor: Cornered Fang (Áp Sát Tử Địa). +12% attack while below 50% health.
  - Minor: Burn the Bridges (Đoạn Hậu Lộ). +8% crit damage.

### 2. Phản Kích (Desperate Reversal)
- **Small:** `crit_damage_pct` +1.5 · `evade_pct` +1.0
- **Stat notables:** Hồi Mã Thương (Parting Thrust): `crit_damage_pct` +2.5 · Lách Cửa Tử (Slip the Blade): `evade_pct` +2.0 · Phản Sát (Counter-Edge): `attack_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Death-Ground Counter (Tử Địa Phản Đòn).** When wounded below 40% health, unleash a free counter hit (`c_trig` 0.55) and gain +20% evade for 3 s (once per 5 s).
  - Minor: Fierce Rebound (Quật Cường). When hit below 45% health, gain +8% crit chance for 3 s (once per 3 s).
  - Minor: Hawk Eye (Mắt Sắc). +8% accuracy.

### 3. Bất Khuất (Unyielding Will)
- **Small:** `defense_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Thiết Cốt (Iron Bone): `defense_pct` +2.5 · Bất Động Tâm (Unshaken Heart): `dao_tam` +2.0 · Kiên Thủ (Last Stand): `defense_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Unyielding Battle Spirit (Bất Khuất Chiến Hồn).** Once per fight, refuse defeat and recover 15% max health plus a 10% max health shield for 4 s.
  - Minor: Iron Grit (Cứng Cỏi). +10% damage dampening while below 40% health.
  - Minor: Steady Mind (Định Tâm). +10% heart demon resistance.

### 4. Thiêu Mệnh (Life-Burning Surge)
- **Small:** `attack_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Huyết Hỏa (Blood Flame): `attack_pct` +2.5 · Phá Phủ (Shatter the Cauldron): `crit_damage_pct` +2.5 · Liệt Diễm (Blazing Vow): `crit_chance_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Blood-Burn Gamble (Nhiên Huyết Đoạt Thắng).** When you fire an art above 25% health, burn 4% current health to empower that art with +24% more damage.
  - Minor: Blood Might (Huyết Lực). +8% armor penetration while below 50% health.
  - Minor: Daring Heart (Liều Thân). +10% status resistance.

### 5. Hoàn Hồn (Back from the Abyss)
- **Small:** `healing_taken_pct` +1.5 · `dao_tam` +1.0
- **Stat notables:** Hồi Sinh (Second Wind): `healing_taken_pct` +2.5 · Tâm Cảnh (Calm Abyss): `dao_tam` +2.0 · Dưỡng Thương (Mend the Scar): `healing_taken_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Abyssal Revival (Hoàn Hồn Tái Khởi).** When you refuse defeat or drop below 20% health, gain +25% healing received and 15% life leech for 5 s (once per 12 s).
  - Minor: Vital Siphon (Hút Huyết). Your crits below 40% health heal 2% max health (once per 2 s).
  - Minor: Survivor's Instinct (Sống Sót). +12% escape chance when severely wounded.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Desperate Ground Reversal (Tuyệt Địa Phản Sát)** | keystone | Below 30% health, every hit is a guaranteed crit and deals +35% more damage | Healing received above 50% health is halved | Tuyệt Cảnh |
| **Undying Extremity (Bất Tử Tuyệt Ý)** | keystone | When you refuse defeat, become untargetable for 1.5 s and gain +40% art speed for 4 s | Maximum health is reduced by 15% | Bất Khuất |
| **Soul-Burn Shatters Heaven (Nhiên Mệnh Phá Thiên)** | keystone | All arts burn 6% current health for +30% more damage | Natural health regeneration is disabled | Thiêu Mệnh |

## Rivalries & Synergies

- **Rival:** `doan_tuyet` (*Desperate Ground Reversal*) vs `tich_luy` (*Hundred Streams Return to Sea*) — reckless all-in at death's door vs patient high-health accumulation.
- **Synergies:** Pairs strongly with `song_hanh` (*Walking Life and Death Together*) or `luu_truyen` (*Everlasting Flame of Posterity*) for multi-layer death-refusal loops.

## World Trial

- **`ev_dao_trial_doan_tuyet`** (`on_fight_end` at `ruin`, `sect`, `wild`): A split stone stele perched on a cliff edge, carved with "Life and Death on One Thread." Offers Glimpse (`doan_tuyet`), Resonance (+1 tree point), Dao Slip (`doan_tuyet`), or a calm departure.
