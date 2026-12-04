# 258 · Đại Dũng Đạo · *Hùng Tâm Vô Úy* (Way of Great Valor)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_dai_dung`
> **Road:** Đại Dũng Lộ (`attack_pct` +2.0)
> **Theme stats:** `attack_pct`, `khi_huyet_pct`, `defense_pct`, `block_rating`, `crit_chance_pct`, `tam_ma_resist_pct`, `dao_tam`, `pierce_pct`

## Build directions

1. **Giant-Slayer Vanguard.** Gain bonus damage, pierce, and ward bypass against shielded or high-health foes.
2. **Low-Health Grit.** Stack damage dampening, attack, and block rating below 50–60% health to turn desperate brawls around.
3. **Clash Momentum.** Convert blocks and incoming hits into critical chance and attack bursts.

## Facets

### 1. Vô Úy (Fearless Heart)
- **Small:** `tam_ma_resist_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Gan Lớn (Great Courage): `tam_ma_resist_pct` +2.5 · Chí Hùng (Heroic Will): `dao_tam` +2.5 · Không Lùi Bước (No Retreat): `dao_tam` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Unflinching Gaze (Nhìn Thẳng Địch Thủ).** Deal +14% damage against foes whose health share is higher than yours.
  - Minor: Lion Heart (Gan Sư Tử). +12% heart-demon resistance.
  - Minor: Firm Will (Chí Cứng). +10% status resistance.

### 2. Xung Phong (Vanguard Charge)
- **Small:** `attack_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Phá Trận (Break the Line): `attack_pct` +2.5 · Xuyên Giáp (Charge Through): `pierce_pct` +2.5 · Mũi Nhọn (Spearhead): `attack_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Shield-Breaker Valor (Phá Tráo Xung Phong).** Gain +16% damage and +12% pierce against shielded foes.
  - Minor: Vanguard Edge (Mũi Tiên Phong). +8% attack.
  - Minor: Iron Shoulder (Vai Sắt). +10% pierce.

### 3. Kiên Cường (Stalwart Grit)
- **Small:** `khi_huyet_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Thân Tráng Kiện (Stalwart Frame): `khi_huyet_pct` +2.5 · Thành Đồng (Bronze Wall): `defense_pct` +2.5 · Cứng Cỏi (Tough Grit): `khi_huyet_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Stand the Line (Giữ Vững Tuyến Đầu).** While below 60% health, gain +12% damage dampening and +12% attack.
  - Minor: Broad Chest (Ngực Rộng). +10% max health.
  - Minor: Dauntless Guard (Thế Thủ Vững). +10% damage dampening.

### 4. Quyết Chiến (Decisive Clash)
- **Small:** `crit_chance_pct` +1.5 · `block_rating` +1.5
- **Stat notables:** Đỡ Gạt Cứng (Firm Parry): `block_rating` +2.5 · Đánh Thẳng (Bold Blow): `crit_chance_pct` +2.5 · Giao Phong (Clash of Arms): `block_rating` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Valor in the Clash (Dũng Khí Giao Phong).** When you block or are hit, gain +10% critical chance and +8% attack for 4 s (once per 3 s).
  - Minor: Heavy Parry (Đỡ Mạnh). +12 block rating.
  - Minor: Bold Strike (Đòn Táo Bạo). +5% critical chance.

### 5. Hào Khí (Heroic Spirit)
- **Small:** `dao_tam` +1.5 · `attack_pct` +1.5
- **Stat notables:** Khí Phách (Heroic Bearing): `dao_tam` +2.5 · Hùng Lực (Mighty Strike): `attack_pct` +2.5 · Tiến Công (Press Forward): `attack_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Roar of Great Valor (Hào Khí Xung Thiên).** On fight start, gain +15% attack and +10 block rating for 6 s.
  - Minor: Fearless March (Tiến Bước). +10% mission income.
  - Minor: Unbroken Morale (Khí Phách Anh Hùng). +8% soul resistance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Fearless Against Giants (Đối Cường Bất Úy)** | keystone | Deal +22% more damage against foes with higher health share than you or active shields, and gain immunity to knockback | Reduces evade by 12% | Vô Úy |
| **Vanguard Shatters All Wards (Tiên Phong Phá Trận)** | keystone | Your hits gain +25% ward bypass and +15% pierce; when you land a crit on a shielded foe, restore 2% max health (once per 2 s) | Reduces escape chance by 20% | Xung Phong |
| **Undying Valor (Bất Khuất Hùng Tâm)** | keystone | While below 50% health, gain +18% damage dampening, +18% attack, and +15 block rating | Reduces art speed by 10% | Kiên Cường |

## Rivalries & Synergies

- **Rival:** `dai_dung` (*Fearless Against Giants*) vs `nhuoc_thuy` (*Softness Overcomes Hardness*) and `tu_do` (*No Chain Can Hold the Wind*); `dai_dung` (*Undying Valor*) vs `kien_nhan` (*Ten-Thousand-Year Granite*).
- **Synergies:** Pairs naturally with physical block-and-counter martial arts.

## World Trial

- **`ev_dao_trial_dai_dung`** (`on_fight_end` at `arena`, `ruin`, `battlefield`): A scarred nameless stone stele standing upright amid scorched earth. Offers Glimpse (`dai_dung`), Resonance (+1 tree point), Dao Slip (`dai_dung`), or a quiet departure.
