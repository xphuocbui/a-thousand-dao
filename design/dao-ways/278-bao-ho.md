# 278 · Bảo Hộ Đạo · *Thánh Vực Bất Xâm* (Way of Sacred Sanctuary)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_bao_ho`
> **Road:** Bảo Hộ Lộ (`ward_efficiency_pct` +2.0)
> **Theme stats:** `ward_efficiency_pct`, `body_shield_pct`, `healing_pct`, `healing_taken_pct`, `defense_pct`, `resist_pct`, `khi_huyet_pct`, `block_rating`, `companion_health_pct`

## Build directions

1. **Unbreakable Sanctuary.** Lock your ward shields with `shield_no_wear`, `shield_floor`, and `shield_hold` so barriers endure sustained pressure.
2. **Overflow-to-Ward Loop.** Convert every `heal_overflow` into fresh ward shields and resistance buffs.
3. **Guardian Bastion.** Cap single-hit burst with `max_hit_hp_share` and survive lethal blows with shield-gated `refuse_down`.

## Facets

### 1. Thánh Vực (Sacred Bastion)
- **Small:** `ward_efficiency_pct` +1.5 · `defense_pct` +1.0
- **Stat notables:** Kết Giới Vững Vàng (Firm Sanctuary): `ward_efficiency_pct` +2.5 · Tường Thành Vàng (Golden Bastion): `defense_pct` +2.5 · Hộ Thân Pháp (Body-Guard Rite): `body_shield_pct` +2.0
- **Effects:**
  - **Major: Unbreakable Sanctuary (Thánh Vực Bất Hoại).** Your ward shields do not wear down naturally and retain a minimum floor of 20% shield strength.
  - Minor: Reinforce the Ward (Gia Cố Kết Giới). +12% ward efficiency.
  - Minor: Sturdy Shell (Thân Giáp Kiên Cố). +10% body shield.

### 2. Dư Trị (Overflow Ward)
- **Small:** `healing_pct` +1.5 · `healing_taken_pct` +1.5
- **Stat notables:** Dư Ân Kết Thuẫn (Overflow Blessing): `healing_pct` +2.5 · Thân Thụ Linh Dược (Receptive Vessel): `healing_taken_pct` +2.5 · Sinh Mệnh Dồi Dào (Abundant Vitality): `khi_huyet_pct` +2.0
- **Effects:**
  - **Major: Overflow-to-Ward (Dư Trị Hóa Thuẫn).** Whenever your healing overflows, convert the excess into a ward shield (up to 15% of max health, once per 1.5 s).
  - Minor: Gentle Mending (Dưỡng Sinh Miên Mật). +10% healing effectiveness.
  - Minor: Smooth Recovery (Thuận Mạch Hồi Phục). +10% healing received.

### 3. Cố Thủ (Steadfast Hold)
- **Small:** `block_rating` +1.5 · `resist_pct` +1.5
- **Stat notables:** Đỡ Chắn Tuyệt Đối (Steadfast Parrying): `block_rating` +2.5 · Kháng Vạn Kiếp (Endure Ten Thousand Trials): `resist_pct` +2.5 · Bất Động Như Sơn (Still as the Peak): `defense_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Steadfast Shield-Hold (Thuẫn Cố Hộ Tâm).** Your shields hold firm against heavy blows (+18% shield hold) and reduce incoming damage by 10% while shielded.
  - Minor: Golden Buckler (Khiên Vàng). +10% block rating.
  - Minor: Spirit Mail (Áo Giáp Linh Lực). +10% all resistances.

### 4. Từ Bi (Compassionate Aid)
- **Small:** `khi_huyet_pct` +1.5 · `healing_pct` +1.5
- **Stat notables:** Sinh Khí Dồi Dào (Full Vitality): `khi_huyet_pct` +2.5 · Hòa Khí Dưỡng Thân (Harmonious Nurture): `healing_pct` +2.5 · Chở Che Đồng Môn (Shelter Allies): `companion_health_pct` +2.0
- **Effects:**
  - **Major: Sanctuary Renewal (Từ Bi Hộ Trì).** Every 4 s, restore 3% of max health and refresh 5% of max health as a ward shield.
  - Minor: Sound Constitution (Thể Phách Khỏe Mạnh). +10% max health.
  - Minor: Sheltered Companion (Linh Thú Bình An). +12% companion health.

### 5. Bình An (Serene Refuge)
- **Small:** `defense_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Vùng Trời Bình Yên (Peaceful Haven): `defense_pct` +2.5 · Tránh Họa Cầu An (Ward Off Harm): `resist_pct` +2.5 · Tâm An Thân Vững (Serene Body): `ward_efficiency_pct` +1.5, `healing_taken_pct` +1.5
- **Effects:**
  - **Major: Serene Cleansing Dome (Bình An Kết Giới).** When your ward absorbs damage, cleanse 1 debuff (once per 4 s) and gain +10% all resistances for 3 s.
  - Minor: Protective Talisman (Hộ Mệnh Phù). +10% defense.
  - Minor: Quiet Sanctuary (Đạo Tràng Tĩnh Lặng). +10% heart demon resistance.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Impervious Golden Sanctuary (Kim Chung Bất Hoại Tráo)** | keystone | Your ward shields gain +30% efficiency, never wear down, and cap incoming single-hit damage at 25% of your max health | Your attack power is reduced by 15% | Thánh Vực |
| **Sweet-Dew Overflow Bastion (Cam Lộ Hải Tráo)** | keystone | All healing you receive is increased by 25%, and every heal overflow grants both a ward shield and +12% all resistances for 4 s | Your crit chance is reduced by 10% | Dư Trị |
| **Guardian of the Sacred Sanctuary (Thánh Vực Thủ Hộ Giả)** | keystone | At fight start, raise a sanctuary shield equal to 25% of your max health; while shielded, you cannot be brought down below 1 health (once per fight) | Your basic attack speed is reduced by 15% | Cố Thủ |

## Rivalries & Synergies

- **Rival:** `bao_ho` (*Impervious Golden Sanctuary*) vs `sat_luc` (*Boundless Sea of Slaughter*) — unbreakable sanctuary fortification vs relentless crimson slaughter.
- **Rival:** `bao_ho` (*Impervious Golden Sanctuary*) vs `tuoc_doat` (*All Wards Stripped to Void*) — unbreakable sanctuary shields vs absolute ward stripping.
- **Synergies:** Pairs naturally with healing-over-time and ward-generation Ways to maintain permanent `heal_overflow` uptime.

## World Trial

- **`ev_dao_trial_bao_ho`** (`on_tribulation_end` at `mountain`, `sect`, `ruin`): A small untouched pavilion amidst scorched stone where a pale golden bell radiates a calm, sheltering glow. Offers Glimpse (`bao_ho`), Resonance (+1 tree point), Dao Slip (`bao_ho`), or a peaceful departure.
