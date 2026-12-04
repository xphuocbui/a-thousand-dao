# 289 · Tỏa Liêm Đạo · *Huyền Xích Tỏa Hồn* (Way of Spirit Chains)

> **Category:** `arms` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_xich_chain`
> **Road:** Huyền Xích Lộ (`accuracy_pct` +2.0)
> **Theme stats:** `accuracy_pct`, `attack_pct`, `pierce_pct`, `basic_speed_pct`, `status_duration_pct`, `crit_chance_pct`, `block_rating`, `defense_pct`

## Build directions

1. **Shackle Progression.** Chain `Snared` into `Bound` and `Hooked` stacks to strip away enemy mobility and escape options.
2. **Barbed Hook & Bleed.** Punish evasive opponents with `was_evaded` hooks and `crit`-triggered `Bleed` stacks.
3. **Iron-Chain Parry.** Block incoming blows to snare attackers and return physical chain-whip damage.

## Facets

### 1. Liên Hoàn (Linked Shackles)
- **Small:** `accuracy_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Vòng Sắt (Iron Ring): `accuracy_pct` +2.5 · Khóa Chân (Ankle Lock): `attack_pct` +2.5 · Liên Xích (Linked Chain): `accuracy_pct` +1.5, `status_duration_pct` +1.5
- **Effects:**
  - **Major: Iron-Link Snare (Thiết Hoàn Khóa Tung).** Your hits apply 1 Snared stack for 3 s; if the target is already Snared, also apply 1 Bound stack (once per 2 s).
  - Minor: True Throw (Ném Chuẩn Xích). +14% accuracy.
  - Minor: Heavy Links (Mắt Xích Dày). +15% status duration.

### 2. Câu Xích (Hooked Chain)
- **Small:** `pierce_pct` +1.5 · `crit_chance_pct` +1.5
- **Stat notables:** Ngạnh Sắt (Iron Barb): `pierce_pct` +2.5 · Móc Sâu (Deep Hook): `crit_chance_pct` +2.0 · Giật Xích (Chain Yank): `pierce_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Barbed Chain-Hook (Độc Câu Tỏa Liêm).** Your hits apply 1 Hooked stack for 4 s (once per 1.5 s); critical hits against Hooked targets inflict 2 Bleed stacks.
  - Minor: Jagged Barb (Lưỡi Ngạnh). +10% pierce.
  - Minor: Slack Yank (Thu Dây Nhanh). When an attack of yours is evaded, apply 1 Hooked stack and gain +15% accuracy for 3 s.

### 3. Tỏa Tung (Pursuit Lock)
- **Small:** `basic_speed_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Khóa Đường (Seal the Path): `accuracy_pct` +2.5 · Cuốn Nhanh (Swift Reel): `basic_speed_pct` +2.5 · Truy Ảnh (Shadow Pursuit): `basic_speed_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: No-Escape Shackle (Vô Độn Tỏa Tung).** Lock down fleeing foes and gain +20% accuracy against Snared or Bound targets.
  - Minor: Tighten Loop (Siết Vòng). Improves success when tracking and hunting spirit beasts.
  - Minor: Swift Reel (Thu Xích Tốc). +10% basic attack speed.

### 4. Cương Xích (Iron Restraint)
- **Small:** `defense_pct` +1.5 · `block_rating` +2.0
- **Stat notables:** Quấn Tay (Coiled Guard): `block_rating` +3.0 · Thiết Cương (Tempered Iron): `defense_pct` +2.5 · Xích Giáp (Chain Mail): `defense_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Chain-Whip Parry (Bàn Xích Phản Chế).** When you block an attack, apply 1 Snared stack to the attacker and return 18% physical damage (once per 1.5 s).
  - Minor: Coiled Parry (Vòng Đỡ). +12 block rating.
  - Minor: Tempered Link (Sắt Rèn). +10% resist.

### 5. Ám Xích (Spirit-Bind)
- **Small:** `status_duration_pct` +1.5 · `pierce_pct` +1.5
- **Stat notables:** Khóa Khí (Qi Fetter): `status_duration_pct` +2.5 · Xuyên Xích (Piercing Link): `pierce_pct` +2.5 · Xiềng Lạnh (Cold Shackle): `attack_pct` +1.5, `status_duration_pct` +1.5
- **Effects:**
  - **Major: Soul-Fetter Chain (Tỏa Hồn Huyền Xích).** While your target is Bound, inflict 1 Heavy Breath stack on pulse every 3 s and gain +15% armor penetration.
  - Minor: Lingering Shackle (Xiềng Lâu Tan). +15% stack duration.
  - Minor: Cold Link (Xích Lạnh). +10% armor penetration.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Nine-Ring Heaven-Locking Chain (Cửu Hoàn Tỏa Thiên Xích)** | keystone | Hits cycle Bound, Snared, and Hooked stacks and deal +22% damage to Bound targets | Art cast speed reduced by 15% | Liên Hoàn |
| **Blood-Iron Hooked Flail (Huyết Thiết Câu Liêm)** | keystone | Hits against Hooked foes inflict 2 Bleed stacks and Hooked targets with 2+ stacks cannot evade | Resist reduced by 12% | Câu Xích |
| **Unbreakable Spirit Shackles (Bất Phá Huyền Tỏa)** | keystone | Lock enemy escape, gain +25% status duration and +25% accuracy | Evade reduced by 15% | Tỏa Tung |

## Rivalries & Synergies

- **Rival:** `xich_chain` (*Unbreakable Spirit Shackles*) vs `tuy_tam` (*Endless Spontaneous Stream*) — iron lockdown vs unrestrained spontaneous flow.
- **Synergies:** Pairs naturally with bleed-heavy arms Ways and accuracy-focused pursuit builds.

## World Trial

- **`ev_dao_trial_xich_chain`** (`on_fight_end` at `ruin`, `mountain`, `secret_realm`): A dark-iron linked chain coiled around a chipped stone pillar, humming with binding intent. Offers Glimpse (`xich_chain`), Resonance (+1 tree point), Dao Slip (`xich_chain`), or leaving it untouched.
