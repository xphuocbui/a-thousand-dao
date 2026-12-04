# 112 · Đỉnh Đạo · *Cửu Đỉnh Trấn Nhạc* (Way of the Nine Tripods)

> **Category:** `craft` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_dinh_tripod`
> **Road:** Cửu Đỉnh Lộ (`defense_pct` +2.0)
> **Theme stats:** `defense_pct`, `khi_huyet_pct`, `attack_pct`, `block_rating`, `resist_pct`, `refine_grade_chance`, `refining_success`, `status_resist_pct`

## Build directions

1. **Unmovable Cauldron Anchor.** Stack defense, max health, and Earth buffs while refusing displacement.
2. **Suppressive Mass Aura.** Blanket foes in Weighed and Pressed stacks, then punish weighed targets with crushing hits.
3. **Furnace-Tempered Guard.** Pair weapon-refining grade bonuses with three-legged block triggers that shield and weigh attackers.

## Facets

### 1. Trọng Đỉnh (Heavy Cauldron)
- **Small:** `defense_pct` +1.5 · `khi_huyet_pct` +1.5
- **Stat notables:** Đồng Bì (Bronze Wall): `defense_pct` +2.5 · Khí Huyết Trầm (Deep Vessel): `khi_huyet_pct` +2.5 · Vững Như Đỉnh (Cauldron Weight): `defense_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Cauldron Mass Anchor (Trọng Đỉnh Trấn Khí).** You cannot be displaced; gain +12% defense and +8% max health.
  - Minor: Bronze Rim (Vỏ Đồng). +10% defense.
  - Minor: Thick Base (Đáy Dày). +8% max health.

### 2. Trấn Áp (Suppressive Weight)
- **Small:** `attack_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Sơn Nhạc Áp (Mountain Press): `attack_pct` +2.5 · Đỉnh Uy (Tripod Majesty): `resist_pct` +2.5 · Trầm Trọng (Heavy Strike): `attack_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Mount Tai Tripod Aura (Thái Sơn Đỉnh Trấn).** Every 4 s, apply 1 Weighed stack to the foe for 5 s; your hits deal +12% more damage against Weighed foes.
  - Minor: Tripod Heavy Aura (Áp Thế). Your crits apply Pressed for 3 s (once per 4 s).
  - Minor: Sunken Might (Khí Trầm). +8% attack.

### 3. Lò Hỏa (Furnace Temper)
- **Small:** `refine_grade_chance` +1.5 · `refining_success` +1.5
- **Stat notables:** Lửa Tam Muội (True Furnace Flame): `refine_grade_chance` +2.5 · Thuần Khí (Pure Temper): `refining_success` +2.5 · Bách Luyện (Hundredfold Forging): `refine_grade_chance` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Cauldron Hearth Flame (Đỉnh Hỏa Phần Tâm).** When you fire an art, gain 1 Fire buff stack and +10% all resistance for 4 s (once per 3 s).
  - Minor: Tripod Glowing Coals (Đỏ Lửa). +12% weapon-refining grade chance.
  - Minor: Purge Slag (Tẩy Tạp). +10% refining success rate.

### 4. Tam Túc (Three-Legged Stance)
- **Small:** `block_rating` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Ba Chân Vững (Three Firm Legs): `block_rating` +2.5 · Không Lung Lay (Unshaken): `status_resist_pct` +2.5 · Chống Đỡ (Brace Impact): `block_rating` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Three-Legged Tripod Stand (Tam Túc Đỉnh Lập).** When you block an attack, apply 1 Weighed stack to the attacker and gain a 3% max-health shield for 4 s (once per 2 s).
  - Minor: Tripod Foot (Chân Đỉnh). +10 block rating.
  - Minor: Steady Core (Định Thần). +10% status resistance.

### 5. Luyện Khí (Vessel Forging)
- **Small:** `attack_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Rèn Thân (Forge the Body): `defense_pct` +2.0, `khi_huyet_pct` +1.0 · Nặng Tựa Núi (Heavy Blow): `attack_pct` +2.5 · Đúc Đỉnh (Cast the Vessel): `attack_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Nine-Turn Tripod Forge (Cửu Chuyển Luyện Đỉnh).** Every 3 hits you land grant 1 Earth buff stack and +6% defense for 6 s (stacks up to 4 times).
  - Minor: Forging Hammer (Búa Rèn). +10% basic attack coefficient.
  - Minor: Heat-Tempered (Chống Lửa). +8% all resistance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Nine Tripods Anchor the Realm (Cửu Đỉnh Trấn Sơn Hà)** | keystone | Every 3 s, apply 1 Weighed stack to the foe and gain +6% defense (stacks up to 5 times) | Your evade is reduced by 15% | Trọng Đỉnh |
| **Thousand-Ton Tripod Crush (Thiên Quân Đỉnh Áp)** | keystone | Your hits against Weighed or Pressed foes deal +24% more damage and apply Pressed for 3 s (once per 4 s) | Your basic speed is reduced by 12% | Trấn Áp |
| **Three Legs Steady Heaven (Tam Túc Định Càn Khôn)** | keystone | While above 50% health, gain +22 block rating and +16% all resistance | Your escape chance is reduced by 15% | Tam Túc |

## Rivalries & Synergies

- **Rival:** `dinh_tripod` (*Nine Tripods Anchor the Realm*) vs `mac_ink` (*Wild Cursive Unbound*) — immovable bronze mass against fluid cursive speed.
- **Synergies:** Works well with block-heavy defense setups and Earth-element forging builds.

## World Trial

- **`ev_dao_trial_dinh_tripod`** (`on_arrive` at `ruin`, `forge`, `sect`): A towering three-legged bronze tripod in a cracked stone courtyard. Offers Glimpse (`dinh_tripod`), Resonance (+1 tree point), Dao Slip (`dinh_tripod`), or a quiet departure.
