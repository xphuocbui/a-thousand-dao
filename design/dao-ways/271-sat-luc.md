# 271 · Sát Lục Đạo · *Sát Ý Thành Luật* (Way of Slaughter)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_sat_luc`
> **Road:** Huyết Sát Lộ (`attack_pct` +2.0)
> **Theme stats:** `attack_pct`, `crit_chance_pct`, `crit_damage_pct`, `pierce_pct`, `basic_speed_pct`, `accuracy_pct`, `stack_effect_pct`, `stack_duration_pct`

## Build directions

1. **Crimson Tide Carnage.** Apply Bleed early and feed Slaughter stacks on every Bleed tick to ramp attack power and basic speed.
2. **Wounded Execution.** Lean into crit chance and crit damage spikes when either combatant drops low, closing fights with block-ignoring finishers.
3. **Blood-Fed Sustain.** Pair Bleed tick leech with Exposed execution triggers to stay aggressive without relying on external healing.

## Facets

### 1. Huyết Nhẫn (Bloodied Edge)
- **Small:** `attack_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Phong Huyết (Blood-Whetted): `attack_pct` +2.5 · Liệt Nhục (Flesh-Rending): `pierce_pct` +2.5 · Hàn Quang Sát (Cold Killing Edge): `attack_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Blood-Edge Opening (Huyết Đao Khai Sát).** Your hits apply 1 Bleed stack for 4 s (once per 1.2 s), and deal +10% damage against bleeding foes.
  - Minor: Blood-Stained Edge (Mũi Đao Thấm Máu). +10% attack power.
  - Minor: Tear the Wound (Xé Vết Thương). +10% pierce.

### 2. Tàn Thương (Wounded Prey)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Đuổi Dấu Máu (Scent of Blood): `crit_chance_pct` +2.0 · Chém Vào Chỗ Yếu (Strike the Vital): `crit_damage_pct` +3.0 · Áp Sát (Relentless Press): `accuracy_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Press the Wounded (Thừa Thắng Truy Sát).** When you are wounded or the foe is below 50% health, gain +18% crit chance and +20% crit damage.
  - Minor: Slaughter-Edge Aim (Nhìn Thấu Sơ Hở). +10% accuracy.
  - Minor: Bloodhound (Săn Đuổi). +12% crit damage.

### 3. Huyết Triều (Crimson Tide)
- **Small:** `stack_effect_pct` +1.5 · `stack_duration_pct` +1.5
- **Stat notables:** Máu Chảy Không Ngừng (Unceasing Flow): `stack_duration_pct` +2.5 · Huyết Độc Thấm Sâu (Deep Crimson): `stack_effect_pct` +2.5 · Bạo Huyết (Surging Vein): `basic_speed_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Crimson Tide Surge (Huyết Triều Cổ Động).** Each time your Bleed ticks on the foe, gain 1 Slaughter stack (cap 8); each stack grants +4% attack and +3% basic speed.
  - Minor: Blood-Fed Blade (Hút Máu Dưỡng Đao). Your Bleed ticks heal you for 15% of tick damage dealt.
  - Minor: Bloodthirst (Khát Máu). +8% basic speed.

### 4. Sát Thế (Killing Momentum)
- **Small:** `basic_speed_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Nhất Kích Tất Sát (Decisive Blow): `attack_pct` +2.5 · Liên Hoàn Sát (Chain Carnage): `basic_speed_pct` +2.5 · Phá Khí (Shatter Spirit): `pierce_pct` +1.5, `crit_damage_pct` +2.0
- **Effects:**
  - **Major: Unstoppable Carnage (Sát Thế Vô Hạn).** On kill or when the foe drops below 30% health, gain +20% damage and +15% basic speed for the rest of the fight (once per fight).
  - Minor: Battlefield Dread (Trấn Áp Chiến Trường). Your crits apply 1 Afraid stack for 3 s (once per 2 s).
  - Minor: Ruthless Toll (Tàn Sát). +8% loot yield from defeated foes.

### 5. Tử Tuyệt (Death Sentence)
- **Small:** `crit_damage_pct` +2.0 · `accuracy_pct` +1.0
- **Stat notables:** Đoạt Mệnh (Claim the Life): `crit_damage_pct` +3.0 · Chí Tử (Lethal Precision): `crit_chance_pct` +2.0 · Vô Hồi (No Turning Back): `attack_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Crimson Execution (Tử Tuyệt Tuyên Cáo).** Crits against foes with 3+ Bleed stacks apply 1 Exposed stack for 3 s and trigger a free strike (`c_trig` 0.30, once per 2 s).
  - Minor: Merciless (Tàn Nhẫn). +15% crit damage.
  - Minor: Cold Slaughter Mind (Sát Tâm Bất Động). +10% heart demon resistance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Boundless Sea of Slaughter (Huyết Hải Vô Biên)** | keystone | At 8 Slaughter stacks, your hits deal +25% more damage and leach 12% of damage dealt as health | Your healing from external pills and arts is reduced by 35% | Huyết Triều |
| **Law of Absolute Slaughter (Sát Lục Pháp Tắc)** | keystone | Each time you land a crit, apply 2 Bleed stacks and deal +15% damage on your next hit | Your block rating and evade are reduced by 15% | Sát Thế |
| **One Thought Execution (Nhất Niệm Tru Tâm)** | keystone | Against foes below 35% health, your hits ignore block and deal +30% crit damage | Your ward shields have 25% less capacity | Tử Tuyệt |

## Rivalries & Synergies

- **Rival:** `sat_luc` (*Boundless Sea of Slaughter*) vs `bao_ho` (*Impervious Golden Sanctuary*) — relentless crimson slaughter vs unbreakable sanctuary fortification.
- **Synergies:** Pairs naturally with Bleed-focused arms or crit-speed builds that accelerate tick frequency.

## World Trial

- **`ev_dao_trial_sat_luc`** (`on_fight_end` at `ruin`, `battlefield`, `wilds`): A chipped stone stele stained an unfading crimson. Offers Glimpse (`sat_luc`), Resonance (+1 tree point), Dao Slip (`sat_luc`), or a calm departure.
