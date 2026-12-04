# 232 · Linh Viên Đạo · *Vân Viên Tiếp Kích* (Way of the Cloud Ape)

> **Category:** `companion` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_linh_vuu`
> **Road:** Viên Hầu Lộ (`companion_speed_pct` +2.0)
> **Theme stats:** `companion_power_pct`, `companion_speed_pct`, `basic_speed_pct`, `evade_pct`, `attack_pct`, `crit_chance_pct`, `crit_damage_pct`, `taming_chance`

## Build directions

1. **Echoing Follow-Up Strikes.** Stack basic speed so every 2nd or 3rd hit triggers a crushing companion follow-up (`c_trig` 0.50–0.65).
2. **Cloud-Leap Evasion.** Use high evade to trigger companion haste, crit surges, and self-healing on dodged blows.
3. **Crushing Crit-Sunder.** Pair high crit damage with Sundered and Pressed debuffs to shatter armored foes.

## Facets

### 1. Vân Dược (Cloud Leap)
- **Small:** `evade_pct` +1.5 · `companion_speed_pct` +1.5
- **Stat notables:** Đạp Vân (Step on Clouds): `evade_pct` +2.5 · Phi Chi (Branch Vault): `companion_speed_pct` +2.5 · Khinh Viên (Light Ape): `evade_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Mist-Branch Vault (Vân Chi Phi Dược).** When you evade an attack, your companion gains +25% speed for 4 s and you gain +10% crit chance for 3 s (once per 1.5 s).
  - Minor: Agile Tail (Đuôi Linh Hoạt). +6% evade.
  - Minor: Wind-Bough Pace (Bước Cành Gió). +10% companion speed.

### 2. Tiếp Chính (Echoing Strike)
- **Small:** `basic_speed_pct` +1.5 · `companion_power_pct` +1.5
- **Stat notables:** Liên Quyền (Linked Blows): `basic_speed_pct` +2.5 · Ảnh Hầu (Shadow Ape): `companion_power_pct` +2.5 · Song Ứng (Twin Response): `basic_speed_pct` +1.5, `companion_speed_pct` +1.5
- **Effects:**
  - **Major: Cloud-Ape Echo (Vân Viên Hồi Âm).** Every 3 hits you land trigger a heavy companion follow-up strike (`c_trig` 0.50, once per 1.5 s).
  - Minor: Quick Paw (Trảo Nhanh). +8% basic speed.
  - Minor: Twin Shadow Blow (Song Ảnh Kích). +10% companion power.

### 3. Toái Thạch (Crushing Palm)
- **Small:** `crit_damage_pct` +2.0 · `attack_pct` +1.0
- **Stat notables:** Phá Nham (Split Rock): `crit_damage_pct` +3.0 · Thiết Tí (Iron Arm): `attack_pct` +2.5 · Trọng Chưởng (Heavy Palm): `companion_power_pct` +1.5, `crit_damage_pct` +2.0
- **Effects:**
  - **Major: Stone-Splitting Fist (Toái Thạch Linh Quyền).** Your critical hits apply 1 Sundered stack for 4 s (once per 1.5 s) and grant +15% companion power for 4 s.
  - Minor: Iron Knuckle (Khớp Sắt). +15% crit damage.
  - Minor: Granite Grip (Tay Đá Hoa). +10% attack.

### 4. Khiếu Linh (Mountain Howl)
- **Small:** `crit_chance_pct` +1.5 · `companion_speed_pct` +1.5
- **Stat notables:** Sơn Khiếu (Peak Cry): `crit_chance_pct` +2.0 · Linh Cảm (Sharp Sense): `companion_power_pct` +2.0, `crit_chance_pct` +1.0 · Cao Sơn (Highland Stride): `companion_speed_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Apex Canopy Cry (Đỉnh Vân Trường Khiếu).** At fight start and every 6 pulses, gain +12% basic speed and +12% companion power for 4 s.
  - Minor: Sharp Instinct (Bản Năng Sắc). +6% crit chance.
  - Minor: Highland Bond (Duyên Sơn Viên). +15% taming chance for spirit beasts.

### 5. Bất Kỳ (Unpredictable Feint)
- **Small:** `evade_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Ảo Bộ (Feint Step): `evade_pct` +2.0, `crit_chance_pct` +1.0 · Lách Khe (Slip the Guard): `attack_pct` +2.0, `basic_speed_pct` +1.0 · Viên Hý (Playful Leap): `companion_speed_pct` +2.0, `evade_pct` +1.0
- **Effects:**
  - **Major: Playful Feint (Hý Vân Nhử Địch).** When your hit is evaded or blocked, gain +15% accuracy and +12% companion speed for 4 s.
  - Minor: Slippery Fur (Lông Mượt Né Đòn). +8% evade.
  - Minor: Heavy Landing (Giáng Đòn Nặng). +10% pierce.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Thousand-Peak Echoing Palm (Thiên Phong Hồi Chưởng)** | keystone | Every 2nd hit you land triggers a crushing follow-up (`c_trig` 0.65, once per 1.0 s) and deals +15% damage | Art speed is reduced by 15% | Tiếp Chính |
| **Shattered Crag Follow-Up (Toái Nhai Tiếp Kích)** | keystone | +30% companion power and +30% crit damage; your critical hits apply 1 Pressed stack (once per 2 s) | Defense is reduced by 15% | Toái Thạch |
| **Nine-Cloud Spirit Ape (Cửu Vân Linh Viên)** | keystone | +18% evade and +20% companion speed; evading an attack restores 2% max health (once per 1.5 s) | Max health is reduced by 12% | Vân Dược |

## Rivalries & Synergies

- **Rival:** `linh_vuu` (*Thousand-Peak Echoing Palm*) vs `phung_hoa` (*Ten-Thousand-Lantern Flash*) — relentless basic-hit follow-ups vs explosive art-driven pyrotechnics.
- **Synergies:** Excels alongside fast basic-attack arms Daos and crit-evade setups.

## World Trial

- **`ev_dao_trial_linh_vuu`** (`on_arrive` at `mountain`, `forest`, `herb_valley`): Paired palm-prints on a mist-wrapped granite ridge. Offers Glimpse (`linh_vuu`), Resonance (+1 tree point), Dao Slip (`linh_vuu`), or a quiet departure.
