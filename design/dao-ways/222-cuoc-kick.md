# 222 · Cước Đạo · *Vô Ảnh Liên Hoàn Cước* (Way of Shadowless Kick)

> **Category:** `arms` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_cuoc_kick`
> **Road:** Vô Ảnh Lộ (`basic_speed_pct` +2.0)
> **Theme stats:** `basic_speed_pct`, `evade_pct`, `crit_chance_pct`, `attack_pct`, `accuracy_pct`, `pierce_pct`, `crit_damage_pct`, `art_speed_pct`

## Build directions

1. **Whirlwind Chain Momentum.** Build up to 6 Kick Momentum stacks via *Shadowless Chain Momentum* (+24% basic speed and +24% attack), either cashing them out with *Sky-Weight Axe Kick* or sustaining max-stack whirlwind kicks with *Nine-Turn Shadowless Kick*.
2. **Off-Guard Exploitation.** Knock foes Off-Guard every 3rd hit with *Whirlwind Leaf-Sweep*, then punish them with *Shadowless Flash Kick* and *Gale-Force Whirlwind*.
3. **Air-Step Evasion.** Gain 2 Kick Momentum stacks and +12% art speed whenever you evade via *Air-Step Chain Kick*.

## Facets

### 1. Liên Hoàn (Chain Momentum)
- **Small:** `basic_speed_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Đá Nối (Follow-Through Kick): `basic_speed_pct` +2.5 · Quấn Thế (Momentum Build): `attack_pct` +2.5 · Liên Cước (Unbroken Chain): `basic_speed_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Shadowless Chain Momentum (Liên Hoàn Cước Thế).** Each hit grants 1 Kick Momentum stack (cap 6, +4% basic speed and +4% attack per stack).
  - Minor: Swift Hip Turn (Xoay Hông Nhanh). +8% basic speed.
  - Minor: Kick Momentum (Đà Cước). +8% attack.

### 2. Toàn Phong (Whirlwind Sweep)
- **Small:** `evade_pct` +1.5 · `basic_speed_pct` +1.0
- **Stat notables:** Quét Gió (Whirlwind Sweep): `evade_pct` +2.5 · Lốc Xoáy (Spinning Heel): `basic_speed_pct` +2.5 · Thân Nhẹ (Wind-Footed): `evade_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Whirlwind Leaf-Sweep (Toàn Phong Tảo Diệp).** Every 3rd hit knocks the foe Off-Guard for 3 s and grants +8% evade for 3 s.
  - Minor: Footwork Evade (Né Bằng Bộ Pháp). +6% evade.
  - Minor: Ankle Sweep (Quét Ngã). Your crits apply 1 Snared stack for 2.5 s (once per 1.5 s).

### 3. Vô Ảnh (Shadowless Snap)
- **Small:** `crit_chance_pct` +1.5 · `accuracy_pct` +1.0
- **Stat notables:** Đá Không Bóng (Shadowless Snap): `crit_chance_pct` +2.0 · Bắt Gót (Heel Catch): `accuracy_pct` +2.5 · Tật Cước (Flash Kick): `crit_chance_pct` +1.5, `crit_damage_pct` +2.0
- **Effects:**
  - **Major: Shadowless Flash Kick (Vô Ảnh Tật Cước).** Against Off-Guard foes, your hits gain +20% critical chance and trigger a bonus follow-up kick (`c_trig` 0.35, once per 1.5 s).
  - Minor: Pointed Toe (Mũi Chân Nhọn). +8% pierce.
  - Minor: Snap Strike (Bật Đá). +6% critical chance.

### 4. Thiên Cân (Falling Axe-Kick)
- **Small:** `pierce_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Bổ Gót (Heel Axe-Drop): `crit_damage_pct` +3.0 · Xuyên Đỡ (Kick Through Guard): `pierce_pct` +2.5 · Trọng Cước (Crushing Heel): `attack_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Sky-Weight Axe Kick (Thiên Cân Trụy Cước).** At 6 stacks of Kick Momentum, consume them on your next hit to deal +35% more damage and apply Sundered for 4 s.
  - Minor: Iron Heel (Gót Cứng). +12% critical damage.
  - Minor: Guard-Breaking Kick (Đạp Vỡ Khiên). +10% armor penetration.

### 5. Khinh Thân (Airborne Stride)
- **Small:** `art_speed_pct` +1.5 · `evade_pct` +1.0
- **Stat notables:** Đạp Không (Air-Step): `evade_pct` +2.5 · Chuyển Thế (Fluid Transition): `art_speed_pct` +2.5 · Phi Cước (Soaring Kick): `basic_speed_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Air-Step Chain Kick (Đạp Không Liên Kích).** When you evade an attack, gain 2 Kick Momentum stacks and +12% art speed for 3 s (once per 1.2 s).
  - Minor: Quick Transition (Nhịp Chuyển Nhanh). +8% art speed.
  - Minor: Swift Footwork (Chạy Đường Dài). +10% travel speed on the world map.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Nine-Turn Shadowless Kick (Cửu Chuyển Vô Ảnh Cước)** | keystone | Kick Momentum no longer resets on Sky-Weight Axe Kick; instead, every 4th hit at max stacks fires a free whirlwind kick (`c_trig` 0.45) | Cannot gain block rating above 10% | Liên Hoàn |
| **Gale-Force Whirlwind (Cuồng Phong Cuốn Lá)** | keystone | Against Off-Guard foes, your hits ignore 30% of their evade and deal +24% more damage | Your defense is reduced by 15% | Toàn Phong |
| **Single Kick Breaks Stance (Nhất Cước Đoạt Thế)** | keystone | Your critical hits apply Off-Guard for 3 s and strip 1 buff stack from the foe (once per 2 s) | Your max health is reduced by 12% | Vô Ảnh |

## Rivalries & Synergies

- **Rival:** `cuoc_kick` (*Single Kick Breaks Stance*) vs `am_khi` (*Feint Concealing Death*) — relentless whirlwind pressure vs concealed traps.
- **Synergies:** Pairs with high-evade footwork and Off-Guard crit synergies.

## World Trial

- **`ev_dao_trial_cuoc_kick`** (`on_arrive` at `mountain`, `forest`, `ruin`): Nine deep footprints spiraling in a closed ring on a stone courtyard where fallen leaves still spin in a lingering eddy. Offers Glimpse (`cuoc_kick`), Resonance (+1 tree point), Dao Slip (`cuoc_kick`), or quiet admiration.
