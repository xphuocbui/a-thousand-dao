# 198 · Áp Chế Đạo · *Thiên Uy Trấn Áp* (Way of Sovereign Suppression)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_ap_che`
> **Road:** Uy Áp Lộ (`dao_tam` +2.0)
> **Theme stats:** `dao_tam`, `resist_pct`, `defense_pct`, `status_resist_pct`, `timer_resist_pct`, `ward_efficiency_pct`, `pierce_pct`, `attack_pct`

## Build directions

1. **Law of Heavy Pressure.** Blanket foes in Weighed, Pressed, Exposed, and Silence to choke their tempo and open their guard.
2. **Sovereign Tribute.** Tax enemy art linh lực costs by +15% to +40% while draining their qi and raising your own ward each time they cast.
3. **Unbowed Mandate.** Pair status immunity with +20% damage against debuffed foes to dominate prolonged control duels.

## Facets

### 1. Uy Áp (Sovereign Pressure)
- **Small:** `dao_tam` +1.5 · `resist_pct` +1.0
- **Stat notables:** Trọng Uy (Heavy Presence): `dao_tam` +2.5 · Bất Động Uy (Unshaken Aura): `resist_pct` +2.5 · Áp Đảo (Overbearing Law): `dao_tam` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Crushing Presence (Thiên Uy Áp Đỉnh).** At fight start and every 6 s, apply 1 Weighed stack to the foe for 4 s.
  - Minor: Heavy Aura (Trọng Khí). +8% defense.
  - Minor: Firm Authority (Định Uy). +10% status resistance.

### 2. Cấm Tĩnh (Silencing Decree)
- **Small:** `status_resist_pct` +1.5 · `timer_resist_pct` +1.0
- **Stat notables:** Cấm Ngôn (Forbid the Chant): `timer_resist_pct` +2.5 · Tĩnh Pháp (Still the Art): `status_resist_pct` +2.5 · Đoạn Quyết (Sever Command): `dao_tam` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Decree of Silence (Cấm Pháp Ngưng Hô).** When the foe fires an art, apply 1 Pressed stack for 3 s (once per 4 s).
  - Minor: Resist Delay (Kháng Thời). +12% timer resistance.
  - Minor: Suppress Pulse (Án Mạch). +8% pierce.

### 3. Hao Phí (Taxing the Foe)
- **Small:** `ward_efficiency_pct` +1.5 · `dao_tam` +1.0
- **Stat notables:** Tăng Phí (Raise the Toll): `dao_tam` +2.5 · Thuế Pháp (Tax the Art): `ward_efficiency_pct` +2.5 · Kiệt Khí (Drain Reserve): `pierce_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Sovereign Ward Toll (Đạo Thuế Trừng Phạt).** Raise the foe's art linh lực cost by 15% and gain 2% max linh lực whenever the foe pays extra cost (once per 2 s).
  - Minor: Cost Penalty (Phạt Chi). +10% ward efficiency.
  - Minor: Heavy Tariff (Áp Giá). In sect missions and diplomacy, sovereign authority grants +10% mission income.

### 4. Trấn Áp (Heavy Suppression)
- **Small:** `defense_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Trấn Sơn (Anchor the Peak): `defense_pct` +2.5 · Phạt Nghịch (Strike the Defiant): `attack_pct` +2.5 · Uy Nghiêm (Stern Majesty): `resist_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Suppress the Defiant (Trấn Áp Quần Hùng).** Your hits against Weighed or Pressed foes deal +14% damage and apply 1 Exposed stack for 3 s (once per 2.5 s).
  - Minor: Commanding Blow (Uy Lực). +8% attack.
  - Minor: Steady Bastion (Kiên Trấn). +8% resistance.

### 5. Thiên Uy (Mandate of Heaven)
- **Small:** `pierce_pct` +1.5 · `resist_pct` +1.0
- **Stat notables:** Sắc Lệnh (Imperial Edict): `pierce_pct` +2.5 · Bất Khuất (Unbowed): `resist_pct` +2.5 · Thiên Pháp (Heavenly Law): `dao_tam` +1.5, `timer_resist_pct` +1.5
- **Effects:**
  - **Major: Unquestioned Mandate (Thiên Uy Vô Khuyết).** While above 60% health, gain +12% damage reduction and +12% pierce.
  - Minor: Subdue (Chế Ngự). Hits have a 20% chance to apply 1 Slowed Time stack for 2 s (once per 3 s).
  - Minor: Sovereign Bearing (Thẩm Trấn). When taming spirit beasts, sovereign pressure aids submission (+10% taming chance).

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Imperial Mandate of Silence (Thiên Uy Cấm Ngôn)** | keystone | Every 8 s, apply Silence to the foe for 1.5 s and 2 Weighed stacks for 4 s | Your own art speed is reduced by 12% | Uy Áp |
| **Heavy Tribute of the Dao (Đạo Pháp Trọng Thuế)** | keystone | Foe arts cost +25% more linh lực; whenever the foe casts an art, drain 4% of their current linh lực and gain a 6% max health ward (once per 3 s) | Your basic attack speed is reduced by 12% | Hao Phí |
| **Unbowed Sovereign Aura (Bất Khuất Uy Nghi)** | keystone | You are immune to Weighed, Pressed, and Silence, and gain +20% damage dealt against debuffed foes | Your evasion is reduced by 15% | Thiên Uy |

## Rivalries & Synergies

- **Rival:** `ap_che` (*Imperial Mandate of Silence*) vs `nguyen_vong` (*Unbroken Great Vow*) — overwhelming sovereign law against unyielding quiet faith.
- **Synergies:** Pairs naturally with `can_bang` and debuff-heavy control builds that starve enemy linh lực.

## World Trial

- **`ev_dao_trial_ap_che`** (`on_arrive` at `sect`, `city`, `ruin`): A towering black stone stele radiating mountain-heavy pressure that slows and strains all ambient qi. Offers Glimpse (`ap_che`), Resonance (+1 tree point), Dao Slip (`ap_che`), or a quiet departure.
