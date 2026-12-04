# 226 · Thần Mộc Đạo · *Thần Mộc Bất Lão* (Way of the World-Tree Bark)

> **Category:** `defense` · **Gating:** `elements.moc >= 30` · **Silhouette:** `sil_than_moc`
> **Road:** Cổ Thụ Lộ (`healing_pct` +2.5)
> **Theme stats:** `healing_pct`, `healing_taken_pct`, `health_regen_pct`, `health_regen_inc_pct`, `body_shield_pct`, `khi_huyet_pct`, `resist_pct`, `defense_pct`

## Build directions

1. **Heal-to-Shield Loop.** Every active heal tick and overheal generates fresh iron-bark shields and Wood buff stacks.
2. **Slow-Decay Bastion.** Slow shield decay by 35% and stack resistances and health regen while shielded.
3. **Heartwood Revival.** Pair periodic debuff cleansing with a once-per-fight down refusal that restores 25% HP and an 18% bark shield.

## Facets

### 1. Thiết Bì (Iron Bark)
- **Small:** `defense_pct` +1.5 · `body_shield_pct` +1.5
- **Stat notables:** Vỏ Sắt (Iron-Grain Bark): `defense_pct` +2.5 · Lớp Vỏ Dày (Thick Cambium): `body_shield_pct` +2.5 · Thân Già (Ancient Bark): `defense_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Iron-Bark Mantle (Thiết Bì Hộ Thân).** Whenever you are healed, gain a 3.5% max-health shield for 4 s (once per 3 s).
  - Minor: Tough Bark (Vỏ Cứng). +10% damage dampening while shielded.
  - Minor: Dense Sap (Nhựa Chắc). +10% ward efficiency.

### 2. Sinh Tức (Living Sap)
- **Small:** `health_regen_pct` +1.5 · `health_regen_inc_pct` +1.5
- **Stat notables:** Mạch Nhựa (Sap Vein): `health_regen_pct` +2.5 · Đâm Chồi (Fresh Sprout): `health_regen_inc_pct` +2.5 · Nhựa Sống (Living Flow): `health_regen_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Living-Sap Pulse (Sinh Tức Mộc Linh).** Every 4 s, heal 3% of your max health and gain 1 Wood buff stack.
  - Minor: Warm Sap (Dòng Nhựa Ấm). +14% health regeneration.
  - Minor: Nurture Sprout (Ươm Mầm). +10% herb growth in your herb field.

### 3. Cổ Thụ (Ancient Trunk)
- **Small:** `khi_huyet_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Rễ Sâu (Deep Root): `khi_huyet_pct` +2.5 · Lõi Gỗ Cứng (Heartwood): `resist_pct` +2.5 · Cội Nguồn (Rooted Trunk): `khi_huyet_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Ancient-Trunk Hold (Cổ Thụ Bất Dao).** Your shields decay 35% slower and grant +10% all resistances while active.
  - Minor: Steady Trunk (Thân Vững). +8% all resistances.
  - Minor: Root Grip (Gốc Rễ). You cannot be knocked back.

### 4. Tán Diệp (Canopy Foliage)
- **Small:** `healing_pct` +1.5 · `healing_taken_pct` +1.5
- **Stat notables:** Lá Xanh (Verdant Canopy): `healing_pct` +2.5 · Hứng Sương (Dew Catcher): `healing_taken_pct` +2.5 · Tán Rộng (Wide Crown): `healing_pct` +1.5, `health_regen_inc_pct` +1.5
- **Effects:**
  - **Major: Canopy Dew Conversion (Tán Diệp Phồn Vinh).** Whenever your healing overflows max health, gain a 4% max-health shield for 4 s (once per 3 s).
  - Minor: Morning Dew (Giọt Sương). +12% healing.
  - Minor: Root Draw (Rễ Hút). +12% healing taken.

### 5. Hồi Xuân (Spring Renewal)
- **Small:** `healing_taken_pct` +1.5 · `health_regen_inc_pct` +1.5
- **Stat notables:** Khí Xuân (Spring Breath): `healing_taken_pct` +2.5 · Tái Sinh (New Shoot): `health_regen_inc_pct` +2.5 · Đổi Lá (Shed the Withered): `healing_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Withered Tree Meets Spring (Khô Mộc Phùng Xuân).** Every 5 s, cleanse 1 debuff; if a debuff was cleansed, heal 3% of your max health.
  - Minor: Tender Leaf (Lá Non). +10% status resistance.
  - Minor: Wood Vitality (Sinh Lực Mộc). +10% health regeneration while shielded.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **World-Tree Iron-Bark Mantle (Thần Mộc Thiết Bì Giáp)** | keystone | Every time you heal, gain a 4% max-health bark shield for 4 s and 1 Wood buff stack (once per 2 s) | Reduces evade by 8% | Thiết Bì |
| **Evergreen Sap Overflow (Vạn Diệp Sinh Huyền Giáp)** | keystone | Gain +25% healing; overhealing grants a 6% max-health bark shield for 5 s (once per 2.5 s) | Reduces critical damage by 15% | Tán Diệp |
| **Rooted Millennium Heartwood (Thần Mộc Tái Sinh Tâm)** | keystone | Once per fight, refuse down, restore 25% max health, and gain an 18% max-health bark shield for 6 s | Cannot use evasion arts while below 30% health | Hồi Xuân |

## Rivalries & Synergies

- **Rival:** `than_moc` (*World-Tree Iron-Bark Mantle*) vs `bep_cook` (*Simmering Cauldron Sustenance*) — living wood regeneration vs simmering cauldron sustenance.
- **Synergies:** Synergizes deeply with Wood healing arts and `bep_cook` / `ho_phach` shield-hold builds.

## World Trial

- **`ev_dao_trial_than_moc`** (`on_breakthrough` at `forest`, `herb_valley`, `secret_realm`): An ancient iron-bark tree sprouting emerald sap armor at the moment of breakthrough. Offers Glimpse (`than_moc`), Resonance (+1 tree point), Dao Slip (`than_moc`), or a quiet departure.
