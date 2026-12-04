# 257 · Nhược Thủy Đạo · *Chí Nhu Dưỡng Sinh* (Way of Soft Water)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_nhuoc_thuy`
> **Road:** Nhược Thủy Lộ (`healing_pct` +2.5)
> **Theme stats:** `healing_pct`, `healing_taken_pct`, `health_regen_pct`, `health_regen_inc_pct`, `evade_pct`, `ward_efficiency_pct`, `linh_luc_regen_inc_pct`, `resist_pct`

## Build directions

1. **Hit-Softening Yield.** Cap single-hit burst damage with `Softness Overcomes Hardness` while turning incoming hits into instant health restoration and dampening.
2. **Ripple Ward Recovery.** Convert ward absorption into simultaneous health and linh lực replenishment.
3. **Endless Water Stream.** Stack Water buffs and amplified healing multipliers to outlast burst-heavy opponents.

## Facets

### 1. Chí Nhu (Supreme Yielding)
- **Small:** `healing_taken_pct` +1.5 · `resist_pct` +1.5
- **Stat notables:** Lấy Nhu Thắng Cương (Yielding Flow): `healing_taken_pct` +2.5 · Nước Êm (Gentle Current): `resist_pct` +2.5 · Mềm Mại (Supple Form): `healing_taken_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Yield to Soften (Nhu Thủy Hóa Kình).** When hit, gain +12% damage dampening and +10% healing taken for 3 s (once per 4 s).
  - Minor: Soft Current (Dòng Mềm). +10% damage dampening.
  - Minor: Water Cushion (Đệm Nước). +8% all resistances.

### 2. Dưỡng Mạch (Nourishing Stream)
- **Small:** `healing_pct` +1.5 · `health_regen_pct` +1.5
- **Stat notables:** Suối Nguồn (Spring Head): `healing_pct` +2.5 · Dòng Chảy Êm (Steady Flow): `health_regen_pct` +2.5 · Tưới Mát (Cool Irrigation): `healing_pct` +1.5, `health_regen_inc_pct` +1.5
- **Effects:**
  - **Major: Gentle Spring Heal (Suối Mát Dưỡng Thân).** When hit, restore 2.5% max health (once per 3.5 s).
  - Minor: Clear Dew (Sương Trong). +12% healing.
  - Minor: Steady Brook (Suối Chảy). +15% health regeneration.

### 3. Thủy Kính (Water-Mirror Reflection)
- **Small:** `evade_pct` +1.5 · `ward_efficiency_pct` +1.5
- **Stat notables:** Tráo Nước (Water Veil): `ward_efficiency_pct` +2.5 · Sóng Lượn (Ripple Dodge): `evade_pct` +2.5 · Mặt Hồ (Still Lake): `ward_efficiency_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Ripple Ward (Sóng Gợn Hộ Thân).** Whenever your ward absorbs damage, restore 2% max health and 2% max linh lực (once per 3 s).
  - Minor: Mirror Surface (Mặt Gương). +10% ward efficiency.
  - Minor: Slippery Flow (Nước Trơn). +6% evade.

### 4. Tích Tiểu (Gathering Drops)
- **Small:** `health_regen_inc_pct` +1.5 · `linh_luc_regen_inc_pct` +1.5
- **Stat notables:** Hợp Lưu (Converging Streams): `health_regen_inc_pct` +2.5 · Mạch Sâu (Deep Spring): `linh_luc_regen_inc_pct` +2.5 · Nước Đầy (Full Basin): `health_regen_inc_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Drops Become a River (Tích Thủy Thành Giang).** Every 4 s, gain 1 Water buff stack and restore 2% max health.
  - Minor: Deep Well (Giếng Sâu). +12% linh lực regeneration rate.
  - Minor: Dewdrop (Giọt Sương). +12% health regeneration rate.

### 5. Hóa Giải (Dissolving Force)
- **Small:** `healing_taken_pct` +1.5 · `evade_pct` +1.5
- **Stat notables:** Lặng Sóng (Calm the Wave): `healing_taken_pct` +2.5 · Lướt Nước (Water Glide): `evade_pct` +2.5 · Hòa Dòng (Merge with Flow): `healing_taken_pct` +1.5, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Dissolve the Surge (Hóa Kình Quy Thủy).** When hit while below 70% health, gain a 5% max-health shield for 4 s (once per 5 s).
  - Minor: Calm Pool (Ao Tĩnh). +10% healing taken.
  - Minor: Quiet Mist (Sương Mờ). +10% herb growth in your herb field.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Softness Overcomes Hardness (Nhu Thắng Cương)** | keystone | Single hits cannot deal more than 18% of your max health; when hit, restore 3% max health (once per 4 s) | Reduces critical chance by 10% | Chí Nhu |
| **Endless Spring of Soft Water (Nhược Thủy Trường Lưu)** | keystone | Gain +25% healing and +25% healing taken; every 5 s, heal 3% max health and gain 1 Water buff stack | Reduces basic attack damage by 12% | Dưỡng Mạch |
| **Water-Mirror Sanctuary (Thủy Kính Thanh Lưu)** | keystone | Gain +20% ward efficiency; when your ward absorbs damage, gain +12% damage dampening for 3 s (once per 3 s) | Reduces armor penetration by 15% | Thủy Kính |

## Rivalries & Synergies

- **Rival:** `nhuoc_thuy` (*Softness Overcomes Hardness*) vs `dai_dung` (*Fearless Against Giants*) — yielding absorption vs relentless frontline aggression.
- **Synergies:** Pairs seamlessly with Water-ward, regen, and herb-cultivation builds.

## World Trial

- **`ev_dao_trial_nhuoc_thuy`** (`on_discover` at `river`, `lake`, `waterfall`): A roaring waterfall plunging into a still jade basin that swallows every ounce of violence in calm ripples. Offers Glimpse (`nhuoc_thuy`), Resonance (+1 tree point), Dao Slip (`nhuoc_thuy`), or a quiet departure.
