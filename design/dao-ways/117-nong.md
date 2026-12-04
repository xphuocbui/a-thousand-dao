# 117 · Nông Đạo · *Tứ Thời Canh Tác* (Way of Spirit Husbandry)

> **Category:** `craft` · **Gating:** `elements.moc >= 30` · **Silhouette:** `sil_nong`
> **Road:** Thanh Điền Lộ (`herb_growth_pct` +2.0)
> **Theme stats:** `herb_growth_pct`, `health_regen_pct`, `health_regen_inc_pct`, `khi_huyet_pct`, `linh_luc_regen_pct`, `healing_pct`, `lifespan_pct`, `stack_duration_pct`

## Build directions

1. **Seasonal Sow-and-Reap.** Accumulate Sow stacks over time for compounding regeneration and damage, or reap every 6th hit for a burst heal and strike.
2. **Deep-Rooted Regen.** Combine Wood buff stacks, health regeneration scaling, and unmoved stability.
3. **Spirit Herb Cultivation.** Boost herb-field growth, yield, and lifespan in world cultivation.

## Facets

### 1. Xuân Canh (Spring Sowing)
- **Small:** `herb_growth_pct` +1.5 · `health_regen_pct` +1.5
- **Stat notables:** Gieo Hạt (Sow the Seed): `herb_growth_pct` +2.5 · Mầm Non (Tender Shoot): `health_regen_pct` +2.5 · Mưa Xuân (Spring Rain): `herb_growth_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Spring Rain Nourishment (Xuân Vũ Nhuận Điền).** Every 4 s, gain 1 Wood buff stack and heal 1.8% max health.
  - Minor: Fertile Loam (Đất Tơi). +15% spirit herb growth.
  - Minor: First Sprout (Nảy Mầm). +12% health regeneration.

### 2. Hạ Vân (Summer Flourish)
- **Small:** `health_regen_inc_pct` +1.5 · `linh_luc_regen_pct` +1.5
- **Stat notables:** Cành Xum Xuê (Lush Canopy): `health_regen_inc_pct` +2.5 · Hút Linh Khí (Draw Earth Qi): `linh_luc_regen_pct` +2.5 · Sinh Trưởng (Vigorous Growth): `health_regen_inc_pct` +1.5, `health_regen_pct` +1.5
- **Effects:**
  - **Major: Midsummer Vitality (Hạ Nhật Sinh Cơ).** While above 50% health, gain +25% health regeneration and +15% linh lực regeneration.
  - Minor: Irrigate (Tưới Nước). +12% health regeneration scaling.
  - Minor: Harvest Morning Dew (Sương Sớm). +10% linh lực regeneration.

### 3. Thu Hoạch (Autumn Harvest)
- **Small:** `healing_pct` +1.5 · `stack_duration_pct` +1.5
- **Stat notables:** Gặt Hái (Golden Sickle): `healing_pct` +2.5 · Tích Lũy (Stored Grain): `stack_duration_pct` +2.5 · Mùa Vàng (Bountiful Yield): `healing_pct` +1.5, `herb_growth_pct` +1.5
- **Effects:**
  - **Major: Autumn Reap (Thu Liễm Quy Nguyên).** Every 4 hits you land heal 2.5% max health and extend your active buff stacks.
  - Minor: Full Grain (Hạt Chắc). +12% healing power.
  - Minor: Preserve Crop (Giữ Mùa). +12% stack duration.

### 4. Đông Tàng (Winter Store)
- **Small:** `khi_huyet_pct` +1.5 · `lifespan_pct` +1.5
- **Stat notables:** Kho Đông (Winter Granary): `khi_huyet_pct` +2.5 · Trường Sinh (Long Season): `lifespan_pct` +2.5 · Ủ Ấm (Banked Hearth): `khi_huyet_pct` +1.5, `health_regen_pct` +1.5
- **Effects:**
  - **Major: Winter Granary Reserve (Đông Tàng Dưỡng Nguyên).** +12% max health; when health drops below 40%, heal 8% max health and gain +20% incoming healing for 5 s (once per 15 s).
  - Minor: Harvest Deep Taproot (Rễ Sâu). +8% max health.
  - Minor: Seasonal Longevity (Tuổi Thọ Dài). +10% lifespan.

### 5. Căn Cố (Deep Root)
- **Small:** `health_regen_pct` +1.5 · `khi_huyet_pct` +1.5
- **Stat notables:** Bám Đất (Grip the Soil): `khi_huyet_pct` +2.5 · Hút Mạch (Draw the Vein): `health_regen_pct` +2.5 · Cây Cổ (Ancient Root): `herb_growth_pct` +1.5, `lifespan_pct` +1.5
- **Effects:**
  - **Major: Deep-Rooted Stillness (Thâm Căn Cố Đế).** You cannot be displaced; gain +12% all resistance and +20% health regeneration.
  - Minor: Soil Vein (Mạch Đất). +10% spirit herb yield.
  - Minor: Evergreen (Xanh Bền). +10% healing power.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Spring Birth of Ten Thousand Herbs (Xuân Sinh Vạn Vật)** | keystone | Every 3 s, gain 1 Sow stack (cap 6); each stack grants +4% health regeneration and +3% damage more | Your crit chance is reduced by 10% | Xuân Canh |
| **Golden Autumn Reap (Thu Thập Kim Mạch)** | keystone | Every 6th hit you land triggers a harvest burst: heal 8% max health and deal +30% more damage on that hit | Your basic speed is reduced by 12% | Thu Hoạch |
| **Unbroken Seasonal Cycle (Sinh Tức Bất Tuyệt)** | keystone | +40% health regeneration and +25% incoming healing; cleanse 1 debuff every 6 s | Your attack is reduced by 10% | Đông Tàng |

## Rivalries & Synergies

- **Rival:** `kien_abode` (*Nine-Palace Golden Sanctuary*) vs `nong` (*Golden Autumn Reap*) — static geometric sanctuary against cyclical seasonal growth.
- **Synergies:** Pairs naturally with Wood-element sustain and `y_med` healing builds.

## World Trial

- **`ev_dao_trial_nong`** (`on_discover` at `herb_valley`, `mountain`, `sect`): A four-season terraced spirit field divided into spring sprouts, summer leaves, golden grain, and frost-banked roots. Offers Glimpse (`nong`), Resonance (+1 tree point), Dao Slip (`nong`), or a quiet departure.
