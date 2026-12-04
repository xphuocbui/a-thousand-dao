# 207 · Sương Đạo · *Ngân Sương Ngưng Cốt* (Way of Hoarfrost)

> **Category:** `element` · **Gating:** `{'variants': {'bang': 30}}` · **Silhouette:** `sil_suong`
> **Road:** Hàn Sương Lộ (`resist_pct` +2.0)
> **Theme stats:** `resist_pct`, `status_duration_pct`, `defense_pct`, `pierce_pct`, `crit_damage_pct`, `accuracy_pct`, `block_rating`, `status_resist_pct`

## Fantasy & Core Loop

Brittle hoarfrost chill slowing fast strikes, shattering exposed guards, and freezing incoming blows.

## Facets

### 1. Sương Giá (Hoarfrost Chill)
- **Small:** `resist_pct` +1.5 · `status_duration_pct` +1.5
- **Stat notables:** Hàn Khí Thấm Da (Biting Rime): `resist_pct` +2.5 · Sương Đọng Lâu (Lingering Frost): `status_duration_pct` +2.5 · Ngưng Kết (Frostbound): `resist_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Hoarfrost Veil (Hàn Sương Trệ Tốc).** When hit, apply Stagnation for 3 s (once per 1.5 s) and slow the attacker's speed.
  - Minor: Frostbitten Edge (Lưỡi Sương Lạnh). Your hits apply 1 Stagnation stack for 3 s (once per 2 s).
  - Minor: Rime Endurance (Băng Tuyết Kéo Dài). +10% status duration.

### 2. Băng Khuynh (Brittle Shatter)
- **Small:** `pierce_pct` +1.5 · `crit_damage_pct` +1.5
- **Stat notables:** Băng Toái (Crystalline Crack): `pierce_pct` +2.5 · Sương Sát (Shatter Frost): `crit_damage_pct` +3.0 · Phá Giáp Hàn (Frost Breach): `pierce_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Brittle Shatter (Toái Băng Phá Sơ Hở).** Hits against Stagnation or Slowed Time foes apply Exposed for 3 s (once per 3 s) and gain +18% crit damage.
  - Minor: Crystalline Fracture (Vết Nứt Băng). +10% pierce.
  - Minor: Ice-Shard Cleave (Chém Vỡ Băng). Your crits apply 1 Sundered stack for 4 s (once per 1.5 s).

### 3. Ngưng Sương (Condensed Rime)
- **Small:** `defense_pct` +1.5 · `block_rating` +1.5
- **Stat notables:** Giáp Sương (Rime Mail): `defense_pct` +2.5 · Băng Thuẫn (Frost Buckler): `block_rating` +2.5 · Tuyết Ngưng (Condensed Snow): `defense_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Rime Carapace (Băng Giáp Ngưng Sương).** At fight start gain a 12% max HP shield for 5 s; while shielded, take 12% less damage.
  - Minor: Frozen Guard (Hộ Vệ Băng). +8 block rating.
  - Minor: Rime Seclusion (Đông Tĩnh). +10% seclusion calm efficiency.

### 4. Hàn Phong (Piercing Frostwind)
- **Small:** `accuracy_pct` +1.5 · `pierce_pct` +1.0
- **Stat notables:** Mắt Sương (Frost Sight): `accuracy_pct` +2.5 · Gió Bấc (North Wind): `pierce_pct` +2.5 · Tê Liệt Kinh Mạch (Numbing Gust): `accuracy_pct` +1.5, `status_duration_pct` +1.5
- **Effects:**
  - **Major: Whiteout Gust (Bạch Sương Trì Hoãn).** Every 3rd hit inflicts Slowed Time for 2 s and grants +12% accuracy.
  - Minor: Snow Sight (Nhìn Xuyên Tuyết). +10% accuracy.
  - Minor: Chill the Pulse (Đông Lạnh Linh Mạch). Hits against Exposed foes burn 2% of their max linh lực (once per 2 s).

### 5. Tĩnh Sương (Still Hoarfrost)
- **Small:** `status_resist_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Tâm Băng (Frost Heart): `status_resist_pct` +2.5 · Sương Thanh (Clear Rime): `resist_pct` +2.5 · Tĩnh Thần (Quiet Chill): `status_resist_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Permafrost Poise (Vĩnh Sương Định Tâm).** +15% status resist; whenever you cleanse a debuff, gain a 4% max HP shield (once per 2 s).
  - Minor: Hoarfrost Clarity (Sương Lành). +10% resist.
  - Minor: Quiet Thaw (Băng Tan Phản Kích). When your shield breaks, deal 40% return damage to the attacker (once per 3 s).

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Hoarfrost Shatter-Seal (Sương Toái Phá Phong)** | keystone | Hits against Exposed foes trigger a free ice shard micro-hit (c_trig 0.35, once per 1.2 s). | Your basic speed cannot exceed +15% | Băng Khuynh |
| **Absolute Zero Stillness (Tuyệt Đối Hàn Tĩnh)** | keystone | Foes affected by Stagnation deal 18% less damage to you. | Your healing taken is reduced by 15% | Sương Giá |
| **Eternal Rime Bastion (Vĩnh Băng Hộ Lũy)** | keystone | Blocking an attack inflicts Stagnation and Sundered for 3 s (once per 1.5 s) and grants a 3% max HP shield. | Your evade is reduced to 0% | Tĩnh Sương |

## Rivalries & Synergies

- **Rival:** `nhat_duong` (*Blazing Zenith*) vs `suong` (*Hoarfrost Shatter-Seal*)

## World Trial

- **`ev_dao_trial_suong`** (`on_discover` at `mountain`, `ruin`, `ice_plain`): Rừng Bạch Sương tĩnh lặng trên đỉnh hàn phong. Offers Glimpse (`suong`), Resonance (+1 tree point), Dao Slip (`suong`), or a quiet departure.
