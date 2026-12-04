# 239 · Khô Vinh Đạo · *Khô Vinh Luân Chuyển* (Way of Wither & Bloom)

> **Category:** `soul` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_kho_vinh`
> **Road:** Khô Vinh Lộ (`x_soul` +2.0)
> **Theme stats:** `x_soul`, `healing_pct`, `healing_taken_pct`, `health_regen_inc_pct`, `status_duration_pct`, `khi_huyet_pct`, `soul_res_pct`, `herb_growth_pct`

## Build directions

1. **Withering Sap Drain.** Stack `withering` and `eroded` ailments on enemies so every damage-over-time tick leeches vitality and fuels `+x_soul`.
2. **Seasonal Pulse Cycling.** Alternate between Wither (`+18%` soul damage) and Bloom (`+20%` healing and `3%` max vitality restore) every 2 pulses.
3. **Overflow Ward & Last-Breath Revival.** Convert excess healing into protective wards or trigger a once-per-fight refusal of defeat below `30%` vitality.

## Facets

### 1. Khô Cạn (Autumn Desiccation)
- **Small:** `x_soul` +1.5 · `status_duration_pct` +1.5
- **Stat notables:** Thu Khô (Autumn Wither): `x_soul` +2.5 · Lạc Diệp (Falling Leaf): `status_duration_pct` +2.5 · Hút Mạch (Drained Sap): `x_soul` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Withered-Root Sap Drain (Khô Mộc Hút Sinh).** Your hits apply 1 Withering stack for 5 s (once per 2 s); when an enemy takes a tick, gain +8% soul damage for 3 s.
  - Minor: Blighted Bark (Héo Tàn). +10% status duration on your ailments.
  - Minor: Parched Husk (Vỏ Khô). +8% soul damage.

### 2. Vinh Sinh (Spring Renewal)
- **Small:** `healing_pct` +1.5 · `healing_taken_pct` +1.5
- **Stat notables:** Xuân Mầm (Spring Bud): `healing_pct` +2.5 · Hồi Sinh (Returning Sap): `healing_taken_pct` +2.5 · Sinh Mạch (Living Vein): `health_regen_inc_pct` +2.0, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Spring-Breeze Revival (Xuân Phong Hồi Vinh).** Every 3 ticks you deal to enemies restore 2.5% of your max vitality.
  - Minor: Verdant Bud (Nụ Xanh). +12% healing power.
  - Minor: Root Nourishment (Dưỡng Căn). Increases herb growth rate by 15% in your herb field.

### 3. Luân Hồi (Seasonal Turn)
- **Small:** `x_soul` +1.5 · `healing_pct` +1.5
- **Stat notables:** Tứ Thời (Four Seasons): `x_soul` +2.0, `healing_pct` +1.5 · Khô Phùng Xuân (Wither Meets Spring): `healing_taken_pct` +2.5 · Sinh Diệt (Wax and Wane): `soul_res_pct` +2.0, `status_duration_pct` +1.5
- **Effects:**
  - **Major: At Wither's End, Bloom (Khô Tận Vinh Lai).** Alternates Wither and Bloom every 2 pulses: Wither grants +18% soul damage; Bloom grants +20% healing and restores 3% max vitality on switch.
  - Minor: Seasonal Breath (Hơi Thở Mùa). On pulse, restore 1.5% max vitality while below 50% vitality.
  - Minor: Fade Then Blossom (Tàn Rồi Nở). +10% healing received.

### 4. Tinh Linh (Wood-Spirit Essence)
- **Small:** `khi_huyet_pct` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Cổ Thụ (Ancient Trunk): `khi_huyet_pct` +2.5 · Linh Chi (Spirit Fungus): `soul_res_pct` +2.5 · Thảo Mộc Tâm (Herb-Spirit Heart): `herb_growth_pct` +2.0, `healing_pct` +1.5
- **Effects:**
  - **Major: Verdant Spirit-Root (Thanh Mộc Dưỡng Hồn).** When you restore vitality, gain +10% soul resistance and +10% soul damage for 4 s (once per 4 s).
  - Minor: Deep Taproot (Rễ Sâu). +10% max vitality.
  - Minor: Spirit-Herb Affinity (Linh Dược Thụ). +10% alchemy success rate.

### 5. Thực Sinh (Parasitic Vitality)
- **Small:** `x_soul` +1.5 · `health_regen_inc_pct` +1.5
- **Stat notables:** Ký Sinh (Parasitic Vine): `x_soul` +2.5 · Hút Tinh (Vitality Sip): `health_regen_inc_pct` +2.5 · Bất Tử Đằng (Undying Vine): `healing_pct` +1.5, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Vitality-Siphoning Blight (Vĩnh Dạ Thực Sinh).** Your ticks leech 12% of their damage as vitality and inflict 1 Eroded stack on crits (once per 2 s).
  - Minor: Leech Sprout (Mầm Ký Sinh). Your ticks leech 6% of their damage as vitality.
  - Minor: Self-Mending Sap (Sinh Khí Tự Hồi). +15% vitality regeneration rate.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **One Thought Withers, One Thought Blooms (Nhất Niệm Khô Vinh)** | keystone | Every tick you deal to a withered foe grants +4% soul damage (stacks up to 6 times) and heals you for 1.2% max vitality | Direct non-tick hit damage is reduced by 12% | Khô Cạn |
| **Endless Seasonal Cycle (Tứ Quý Trường Xuân)** | keystone | Each time you heal above full vitality, convert overflow into a ward shield and gain +15% soul damage for 4 s | Spirit qi regeneration is reduced by 15% | Luân Hồi |
| **Withered Tree Greets the Sun (Khô Mộc Phùng Dương)** | keystone | When falling below 30% vitality once per fight, refuse defeat at 8% vitality, cleanse 2 ailments, and inflict 3 Withering stacks | Healing received from pills is reduced by 20% | Thực Sinh |

## Rivalries & Synergies

- **Rival:** `kho_vinh` (*One Thought Withers, One Thought Blooms*) vs `thanh_tinh` (*White Lotus Untainted by Mud*) — lingering decay ticks vs spotless purification.
- **Synergies:** Pairs naturally with wood/poison/over-time builds and alchemy-focused cultivators.

## World Trial

- **`ev_dao_trial_kho_vinh`** (`on_discover` at `herb_valley`, `ruin`, `wild`): An ancient tree half-withered to gray bark and half-blooming with emerald shoots beside a brook. Offers Glimpse (`kho_vinh`), Resonance (+1 tree point), Dao Slip (`kho_vinh`), or a quiet departure.
