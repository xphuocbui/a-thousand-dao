# 250 · Tinh Tú Đạo · *Chu Thiên Tinh Tú* (Way of the Constellations)

> **Category:** `heaven` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_tinh_tu`
> **Road:** Tinh Hà Lộ (`attack_pct` +2.0)
> **Theme stats:** `attack_pct`, `crit_chance_pct`, `crit_damage_pct`, `art_speed_pct`, `element_affinity_pct`, `accuracy_pct`, `linh_luc_pct`, `than_thuc_pct`

## Build directions

1. **Orbiting Starlight Salvo.** Generate Starlight stacks passively and via arts/crits, then spend them on celestial bolts or a 3-bolt Meteor Fall salvo.
2. **Twenty-Eight Lunar Mansions.** Scale Starlight up to 12 stacks for massive passive +attack and +crit chance without spending stacks unnecessarily.
3. **Northern Dipper Safeguard.** Use Black Tortoise ward shields at 6+ stacks and *Northern Dipper Life-Star* to survive fatal blows.

## Facets

### 1. Tử Vi (North Star Throne)
- **Small:** `attack_pct` +1.5 · `linh_luc_pct` +1.0
- **Stat notables:** Đế Tinh Chiếu (Emperor Star): `attack_pct` +2.5 · Bắc Cực Định (Polar Anchor): `accuracy_pct` +2.5 · Tử Vi Đế Khí (Purple Throne Aura): `attack_pct` +1.5, `element_affinity_pct` +1.5
- **Effects:**
  - **Major: Orbiting Starlight (Tử Vi Quần Tinh).** Every 2 s in combat, gain 1 Starlight stack (cap 8); at 4+ stacks, firing an art releases a celestial bolt (`c_trig` 0.40, consumes 2 stacks).
  - Minor: Starlight Sheen (Tinh Huy). +10% attack.
  - Minor: Astral Reservoir (Tinh Hải). +8% max linh lực.

### 2. Thanh Long Tinh (Azure Dragon Mansions)
- **Small:** `art_speed_pct` +1.5 · `element_affinity_pct` +1.0
- **Stat notables:** Giác Cang Khởi (Horn & Neck Rise): `art_speed_pct` +2.5 · Đông Phương Thanh Huy (Eastern Azure Glow): `element_affinity_pct` +2.5 · Long Tinh Tật Dược (Dragon Leap): `art_speed_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Seven Azure Mansions (Thanh Long Thất Tú).** Each art fired grants 1 Starlight stack and +8% art speed for 3 s (once per 1.5 s).
  - Minor: Eastern Star (Đông Tinh). +8% art speed.
  - Minor: Azure Ray (Thanh Mang). +10% elemental affinity.

### 3. Bạch Hổ Tinh (White Tiger Mansions)
- **Small:** `crit_chance_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Khuê Lâu Lệ (Sharp Western Stars): `crit_chance_pct` +2.5 · Canh Kim Tinh Mang (Metal Starlight): `crit_damage_pct` +3.0 · Bạch Hổ Sát Huy (Tiger Glare): `attack_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Seven White Tiger Mansions (Bạch Hổ Thất Tú).** Your critical hits deal +18% critical damage and grant 1 Starlight stack (once per 1.2 s).
  - Minor: Western Star (Tây Tinh). +6% critical chance.
  - Minor: Piercing Ray (Sát Mang). +12% critical damage.

### 4. Chu Tước Tinh (Vermilion Bird Mansions)
- **Small:** `accuracy_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Tỉnh Quỷ Chiếu (Southern Radiance): `accuracy_pct` +2.5 · Tinh Hỏa Dực (Starfire Wings): `element_affinity_pct` +2.5 · Nam Phương Thần Huy (Southern Brilliance): `crit_damage_pct` +2.0, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Seven Vermilion Mansions (Chu Tước Thất Tú).** Your celestial bolts and crits apply 1 Burn stack for 4 s and deal +15% more damage against Burning foes.
  - Minor: Southern Star (Nam Tinh). +10% accuracy.
  - Minor: Stargazing (Ngưỡng Vọng Tinh Không). +8% thần thức.

### 5. Huyền Vũ Tinh (Black Tortoise Mansions)
- **Small:** `than_thuc_pct` +1.5 · `linh_luc_pct` +1.0
- **Stat notables:** Đẩu Ngưu Trấn (Dipper & Ox Guard): `than_thuc_pct` +2.5 · Bắc Phương Huyền Quang (Northern Astral Veil): `linh_luc_pct` +2.5 · Huyền Vũ Tĩnh Chiếu (Tortoise Starlight): `than_thuc_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Seven Black Tortoise Mansions (Huyền Vũ Thất Tú).** When Starlight reaches 6+ stacks, gain a 5% max health ward shield and +12% all resistance for 4 s (once per 5 s).
  - Minor: Northern Star (Bắc Tinh). Start combat with 3 Starlight stacks.
  - Minor: Quiet Starlight (Tĩnh Chiếu). Gain +10% breakthrough insight when meditating under night skies.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Twenty-Eight Lunar Mansions (Nhị Thập Bát Tú)** | keystone | Orbiting Starlight stacks cap at 12; each active Starlight stack grants +2.5% attack and +2% critical chance | Your max health is reduced by 10% | Tử Vi |
| **Meteor Fall from the Firmament (Tinh Vẫn Thiên Giáng)** | keystone | At 8+ Starlight stacks, your next art unleashes a 3-bolt meteor salvo (`c_trig` 0.35 each) and consumes 4 stacks | Your basic hit speed is reduced by 12% | Thanh Long Tinh |
| **Northern Dipper Life-Star (Bắc Đẩu Hộ Mệnh)** | keystone | Once per fight, on fatal damage while holding 4+ Starlight stacks, refuse defeat at 15% health and consume all Starlight | Your healing received is reduced by 15% | Huyền Vũ Tinh |

## Rivalries & Synergies

- **Rival:** `thai_cuc` (*Four Taels Move a Thousand Catties*) vs `tinh_tu` (*Meteor Fall from the Firmament*) — reactive circular parrying vs overwhelming celestial bombardment.
- **Synergies:** Pairs well with crit-art builds and fire/starlight status synergies.

## World Trial

- **`ev_dao_trial_tinh_tu`** (`on_breakthrough` at `sect`, `wild`, `ruin`): An ancient stone observatory bathed in descending ribbons of starlight from twenty-eight constellations. Offers Glimpse (`tinh_tu`), Resonance (+1 tree point), Dao Slip (`tinh_tu`), or a quiet departure.
