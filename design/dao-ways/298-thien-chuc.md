# 298 · Thiên Chức Đạo · *Kinh Vĩ Chức Thiên* (Way of Celestial Weaving)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_thien_chuc`
> **Road:** Thiên Chức Lộ (`formation_power_pct` +2.0)
> **Theme stats:** `formation_power_pct`, `talisman_power_pct`, `art_speed_pct`, `art_cost_pct`, `talisman_ink_pct`, `formation_upkeep_pct`, `ward_efficiency_pct`, `linh_luc_pct`, `talisman_success`

## Build directions

1. **Warp and Weft.** Each art fired grants 1 Loom Thread stack (cap 8); each stack grants +3% art speed and +3% damage.
2. **Talisman-Array Fusion.** Every 3rd art fired triggers a woven talisman bolt (c_trig 0.4) and reduces the next art's cost by 20%.
3. **Seamless Tension.** When you fire an art at 4 or more Loom Thread stacks, restore 3% max linh lực (once per 2.5 s).

## Facets

### 1. Kinh Vĩ Tuyến (Warp and Weft)
- **Small:** `art_speed_pct` +2.0 · `formation_power_pct` +1.5
- **Stat notables:** Sợi Kinh (Warp Thread): `formation_power_pct` +2.5 · Sợi Vĩ (Weft Thread): `art_speed_pct` +2.5 · Dệt Khít (Tight Weave): `art_speed_pct` +1.5, `talisman_power_pct` +2.0
- **Effects:**
  - **Major: Thiên Cơ Dệt Lưới (Weaving the Celestial Loom).** Each art fired grants 1 Loom Thread stack (cap 8); each stack grants +3% art speed and +3% damage.
  - Minor: Đưa Thoi (Throw the Shuttle). +8% art speed.
  - Minor: Nối Chỉ Trận (Thread the Array). +10% formation power.

### 2. Phù Trận Hợp (Talisman-Array Fusion)
- **Small:** `talisman_power_pct` +2.0 · `formation_power_pct` +1.5
- **Stat notables:** Phù Dẫn Trận (Talisman Leads Array): `talisman_power_pct` +2.5 · Trận Hộ Phù (Array Guards Talisman): `formation_power_pct` +2.5 · Song Dệt (Twin Weave): `talisman_power_pct` +2.0, `art_cost_pct` +1.5
- **Effects:**
  - **Major: Phù Trận Tương Sinh (Talisman and Array Entwined).** Every 3rd art fired triggers a woven talisman bolt (c_trig 0.4) and reduces the next art's cost by 20%.
  - Minor: Mực Bền (Steady Ink). +10% talisman power.
  - Minor: Tiết Kiệm Phù Mặc (Conserve Talisman Ink). +12% talisman ink.

### 3. Tiết Tuyến (Seamless Tension)
- **Small:** `art_cost_pct` +2.0 · `linh_luc_pct` +1.5
- **Stat notables:** Ít Hao Sợi (Lean Thread): `art_cost_pct` +2.5 · Cuộn Tơ Đầy (Full Spool): `linh_luc_pct` +2.5 · Trận Bền (Low Array Drain): `formation_upkeep_pct` +2.0, `art_cost_pct` +1.5
- **Effects:**
  - **Major: Thu Tơ Hồi Khí (Reeling the Thread).** When you fire an art at 4 or more Loom Thread stacks, restore 3% max linh lực (once per 2.5 s).
  - Minor: Giảm Hao Tổn (Reduced Cost). +10% art cost reduction.
  - Minor: Vận Trận Nhẹ (Light Array Upkeep). +12% formation upkeep reduction.

### 4. Thiên Y Bảo (Celestial Mantle)
- **Small:** `ward_efficiency_pct` +2.0 · `talisman_power_pct` +1.5
- **Stat notables:** Áo Dệt Mây (Cloud-Woven Robe): `ward_efficiency_pct` +2.5 · Lưới Hộ Thân (Woven Ward): `ward_efficiency_pct` +2.0, `linh_luc_pct` +1.5 · Vẽ Phù Nhanh (Swift Brush): `talisman_success` +2.5
- **Effects:**
  - **Major: Thiên Y Vô Phùng (Seamless Celestial Robe).** Every 2nd art fired grants a 4% max-health shield for 4 s and 1 Wood buff stack.
  - Minor: Lụa Linh (Spirit Silk). +10% ward efficiency.
  - Minor: Khéo Tay Dệt Phù (Skilled Talisman Craft). +10% talisman success.

### 5. Lưới Trời (Sky Net)
- **Small:** `art_speed_pct` +1.5 · `formation_power_pct` +2.0
- **Stat notables:** Thắt Nút (Tight Knot): `formation_power_pct` +2.5 · Vây Khốn (Closing Mesh): `art_speed_pct` +2.5 · Mắt Lưới Dày (Fine Mesh): `art_cost_pct` +2.0, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Thiên La Khít Khao (Tightening Sky Net).** Your arts inflict 1 Snared stack for 3 s (once per 1.5 s); foes with 4 or more Snared stacks take +12% damage.
  - Minor: Giữ Chỉ (Hold the Line). +10% talisman keep chance.
  - Minor: Dệt Đạo Trong Tĩnh (Weave in Stillness). +4% cultivation speed.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Cửu Thiên Thần Chức (Nine-Heaven Celestial Loom)** | keystone | Loom Thread cap increases to 12; at 12 stacks, every art fired also triggers a free woven hit (c_trig 0.45, once per 1.5 s). | Your basic attack damage is reduced by 20% | Kinh Vĩ Tuyến |
| **Vạn Phù Quy Nhất Trận (Ten Thousand Talismans in One Array)** | keystone | Talismans fire 30% faster and cost 25% less linh lực. | Your physical armor penetration is reduced by 20% | Phù Trận Hợp |
| **Thiên La Địa Võng (Heaven-and-Earth Snaring Web)** | keystone | At 8 or more Loom Thread stacks, your arts cannot be evaded and strip 1 enemy buff stack on hit (once per 2 s). | Your max health is reduced by 10% | Lưới Trời |

## Rivalries & Synergies

- **Rival:** `bat_dinh` (*Ten-Thousand-Shift Body*) vs `thien_chuc` (*Nine-Heaven Celestial Loom*).
- **Synergies:** Chain rapid formation and talisman casts that accelerate and reinforce your wards.

## World Trial

- **`ev_dao_trial_thien_chuc`** (`on_secret_realm` at `secret_realm`, `ruin`, `sect`): Khung Cửi Ngọc dệt sợi trận văn. Offers Glimpse (`thien_chuc`), Resonance (+1 tree point), Dao Slip (`thien_chuc`), or a quiet departure.
