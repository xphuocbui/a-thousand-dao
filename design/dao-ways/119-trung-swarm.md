# 119 · Trùng Đạo · *Vạn Trùng Thực Cốt* (Way of Spirit Insects)

> **Category:** `companion` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_trung_swarm`
> **Road:** Bách Trùng Lộ (`companion_speed_pct` +2.0)
> **Theme stats:** `companion_speed_pct`, `companion_power_pct`, `stack_duration_pct`, `taming_chance`, `pierce_pct`, `evade_pct`, `resist_pen_pct`, `status_resist_pct`

## Build directions

1. **Chitin Corrosion Swarm.** Stack `Eroded` on foes with rapid hits so your companion gains scaling power and speed while gnawing through heavy armor.
2. **Venomous Tick Attrition.** Extend Wood debuff stacks, leech from periodic ticks, and drain enemy linh lực on every tick dealt.
3. **Cicada Molt Evasion.** Pair high evade and periodic shield molts with free Wood swarm counter-stings whenever you dodge.

## Facets

### 1. Nghĩ Trùng (Swarming Brood)
- **Small:** `companion_speed_pct` +1.5 · `taming_chance` +1.5
- **Stat notables:** Khai Sào (Open the Hive): `companion_speed_pct` +2.5 · Dẫn Bầy (Call the Swarm): `companion_speed_pct` +1.5, `companion_power_pct` +1.5 · Ngự Trùng Sách (Insect Taming Scroll): `taming_chance` +3.0
- **Effects:**
  - **Major: Myriad Insects Take Flight (Vạn Trùng Tề Phi).** Your companion gains +14% companion speed and +8% companion power for the first 10 s of each fight.
  - Minor: Restless Brood (Đàn Trùng Xao Động). +10% companion speed.
  - Minor: Tame Rare Broods (Thuần Hóa Kỳ Trùng). Beast and insect taming attempts gain +15% success chance.

### 2. Thực Giáp (Chitin Corrosion)
- **Small:** `pierce_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Gặm Giáp (Gnaw the Plate): `pierce_pct` +2.5 · Xuyên Xác (Bore the Shell): `resist_pen_pct` +2.5 · Toan Dịch (Acidic Ichor): `pierce_pct` +1.5, `companion_power_pct` +1.5
- **Effects:**
  - **Major: Armor-Gnawing Mandibles (Phệ Giáp Độc Nha).** Every 3 hits you or your swarm land inflict 1 Eroded stack for 5 s (once per 1.5 s).
  - Minor: Serrated Mandible (Răng Cưa Mảnh). +10% armor penetration.
  - Minor: Split Chitin (Phá Xác Tầng). Hits against Eroded foes deal L5 +10.

### 3. Cổ Độc (Venomous Hive)
- **Small:** `stack_duration_pct` +2.0 · `companion_power_pct` +1.0
- **Stat notables:** Nuôi Cổ (Breed the Gu): `stack_duration_pct` +3.0 · Độc Ti (Venom Thread): `companion_power_pct` +2.0, `stack_duration_pct` +1.5 · Kháng Độc Mạch (Venom-Hardened Vein): `status_resist_pct` +2.5
- **Effects:**
  - **Major: Hundred-Venom Swarm (Bách Độc Quấn Thân).** Every 2 s in combat, your swarm inflicts 1 Wood debuff stack for 4 s and extends active debuffs by +10%.
  - Minor: Lingering Sting (Tàn Độc Lưu Lại). +15% elemental stack duration.
  - Minor: Blood-Fed Brood (Hút Huyết Nuôi Bầy). Gain +2% leech on periodic damage ticks.

### 4. Giáp Xác (Living Carapace)
- **Small:** `evade_pct` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Lột Xác (Molt the Shell): `evade_pct` +2.5 · Giáp Trùng Hộ Thể (Chitin Ward): `status_resist_pct` +2.5 · Phi Dực (Fluttering Wing): `evade_pct` +1.5, `companion_speed_pct` +1.5
- **Effects:**
  - **Major: Golden Cicada Molt (Kim Thiền Thoát Xác).** Once per 12 s when you take a hit, gain a 10% max-health shield for 4 s and +8% evade for 3 s.
  - Minor: Hardened Carapace (Vỏ Cứng Kháng Độc). +10% status resistance.
  - Minor: Leaf-Mantle Camouflage (Ẩn Mình Dưới Lá). In herb valleys and forests, gather +12% more spirit herbs.

### 5. Trích Huyết (Leeching Sting)
- **Small:** `companion_power_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Hút Tinh (Siphon Essence): `companion_power_pct` +2.5 · Châm Hút Khí (Qi-Siphoning Proboscis): `resist_pen_pct` +2.0, `pierce_pct` +1.0 · Bầy Đói Khát (Ravenous Cloud): `companion_speed_pct` +2.0
- **Effects:**
  - **Major: Swarm Counter-Sting (Phi Trùng Phản Kích).** When you evade an attack, your swarm immediately delivers a free Wood hit (`c` 0.35, once per 1.5 s).
  - Minor: Fast-Acting Ichor (Nọc Thấm Nhanh). Your hits against foes with Wood debuffs restore 1% max health (once per 2 s).
  - Minor: Dense Cloud (Đàn Dày Đặc). +6% evade.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Thousand-Mandible Attrition (Trăm Ngàn Mũi Gặm)** | keystone | Each Eroded stack on the foe grants your swarm +6% companion power and +4% companion speed (up to 5 stacks) | Your direct basic attacks deal 20% less damage (`L2` -20) | Thực Giáp |
| **Myriad-Gu Soul Devour (Vạn Cổ Phệ Hồn)** | keystone | Whenever a periodic tick damages the foe, inflict 1 Wood debuff stack (once per 1 s) and drain 1% of their max linh lực | Your own healing taken is reduced by 20% | Cổ Độc |
| **Endless Sky-Swarm (Thiên Trùng Bất Tận)** | keystone | Gain +25% companion speed and +15% companion power; every 5th hit triggers a bonus Wood swarm strike (`c` 0.45) | Your max health is reduced by 15% | Nghĩ Trùng |

## Rivalries & Synergies

- **Rival:** `trung_swarm` (*Endless Sky-Swarm*) vs `phuong` (*Nine-Plume Conflagration*) — relentless chitinous swarm attrition vs purifying solar phoenix flame.
- **Synergies:** Pairs naturally with Wood/Poison builds and high-tempo companion companions.

## World Trial

- **`ev_dao_trial_trung_swarm`** (`on_discover` at `herb_valley`, `forest`, `ruin`): An ancient jade-silk hive beneath a hollow root where thousands of spirit insects gnaw refined iron in unison. Offers Glimpse (`trung_swarm`), Resonance (+1 tree point), Dao Slip (`trung_swarm`), or a quiet departure.
