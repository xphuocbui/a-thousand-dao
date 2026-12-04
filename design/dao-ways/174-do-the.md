# 174 · Độ Thế Đạo · *Phổ Độ Chúng Sinh* (Way of World-Deliverance)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_do_the`
> **Road:** Độ Thế Lộ (`status_resist_pct` +2.0)
> **Theme stats:** `status_resist_pct`, `healing_pct`, `resist_pct`, `soul_res_pct`, `tam_ma_resist_pct`, `linh_luc_regen_pct`, `dao_tam`, `ward_efficiency_pct`

## Build directions

1. **Lotus Purification.** Cleanse debuffs automatically every few pulses while healing and generating shields on every cleanse.
2. **Turn Poison into Nectar.** Stack tick block and convert 25% of incoming periodic damage into healing, countering bleed/burn/miasma builds.
3. **Radiant Soul Halo.** Build towering soul resist, status resist, and Silence immunity to neutralize control and soul-strike foes.

## Facets

### 1. Tịnh Hóa (Purification)
- **Small:** `healing_pct` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Tẩy Trần (Wash Away Dust): `status_resist_pct` +3.0 · Cam Tuyền (Pure Spring): `healing_pct` +3.0 · Thanh Tịnh (Spotless): `dao_tam` +2.0, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Universal Deliverance (Phổ Độ Chúng Sinh).** Every 4 pulses cleanse 1 debuff and heal 2.5% max HP.
  - Minor: Cleanse the Taint (Rửa Sạch). +10% status resist.
  - Minor: Drop of Pure Water (Giọt Tịnh Thủy). +10% healing dealt.

### 2. Giải Độc (Purging Corruption)
- **Small:** `resist_pct` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Trừ Độc (Purge Venom): `resist_pct` +3.0 · Hóa Ách (Dissolve Bane): `status_resist_pct` +3.0 · Chặn Trọc (Block Corruption): `ward_efficiency_pct` +2.0, `resist_pct` +1.5
- **Effects:**
  - **Major: Dispel Calamity (Tiêu Tai Giải Ách).** Gain +20% tick block against periodic damage and +15% status resist.
  - Minor: Ward Against Miasma (Chắn Độc Khí). +12% tick block.
  - Minor: Clear the Miasma (Giải Trọc). +10% resist.

### 3. Từ Quang (Radiant Benevolence)
- **Small:** `resist_pct` +1.5 · `ward_efficiency_pct` +1.5
- **Stat notables:** Hộ Hồn Quang (Soul-Guarding Light): `soul_res_pct` +3.0 · Từ Tráo (Merciful Ward): `ward_efficiency_pct` +3.0 · Chiếu Sáng (Gentle Radiance): `tam_ma_resist_pct` +2.0, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Radiant Benevolence (Từ Bi Quang Chiếu).** Gain +20% soul resist and +15% ward power.
  - Minor: Benign Light (Ánh Lành). +12% soul resist.
  - Minor: Halo Ward (Vòng Quang). +12% ward power.

### 4. Cứu Độ (Deliverance)
- **Small:** `resist_pct` +1.5 · `healing_pct` +1.5
- **Stat notables:** Tiếp Khí (Renew Breath): `linh_luc_regen_pct` +2.5 · Tịnh Ma (Quell Inner Demons): `tam_ma_resist_pct` +2.5 · Thiện Nguyện (Goodwill): `dao_tam` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: Transform Affliction (Hóa Giải Oán Khí).** When a foe applies a status to you, restore 4% max linh lực and gain 1 Grace stack (+4% healing, cap 5, once per 2 s).
  - Minor: Shrine Blessings (Thiện Duyên Độ Thế). At world shrines, receive +15% blessing potency and lower tâm ma.
  - Minor: Pure Spirit Well (Nguồn Linh Thanh). +10% linh lực regen.

### 5. Viên Mãn (Serene Completion)
- **Small:** `resist_pct` +1.5 · `healing_pct` +1.5
- **Stat notables:** Tâm Viên (Whole Heart): `dao_tam` +3.0 · An Tường (Serene Grace): `resist_pct` +2.5, `ward_efficiency_pct` +1.5 · Vô Ưu (Untroubled): `status_resist_pct` +2.0, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Golden Body of Deliverance (Kim Thân Độ Thế).** Whenever you cleanse a debuff, gain a 5% max HP shield for 4 s (once per 2 s).
  - Minor: Harmonious (Viên Dung). +10% resist.
  - Minor: Pure Frame (Thân Thanh Tịnh). Every 5 pulses gain a 4% max HP ward shield for 3 s.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Lotus of Pure Deliverance (Tịnh Liên Độ Thế)** | keystone | Every 2 pulses cleanse 1 debuff and heal 3% max HP | Your attack is reduced by 15% | Tịnh Hóa |
| **Turn Poison into Nectar (Hóa Độc Vi Cam Lộ)** | keystone | Convert 25% of incoming tick damage into healing and gain +20% tick block | Your critical chance is reduced by 15% | Giải Độc |
| **Radiant Halo of Salvation (Phật Quang Phổ Chiếu)** | keystone | Gain +25% soul resist, +20% status resist, and immunity to Silence | Your pierce is reduced by 20% | Viên Mãn |

## Rivalries & Synergies

- **Rival:** `do_the` (*Lotus of Pure Deliverance*) vs `thuan_phac` (*Uncarved Block Supremacy*) — radiant purifying artifice versus raw unadorned martial force.
- **Synergies:** Pairs naturally with `hieu_sinh` for overflow-heal shields or `tich_tinh` for control/soul immunity.

## World Trial

- **`ev_dao_trial_do_the`** (`on_discover` at `shrine`, `sect`, `village`): A softly glowing white stone lotus pedestal that turns drifting miasma into cool, clear mist. Offers Glimpse (`do_the`), Resonance (+1 tree point), Dao Slip (`do_the`), or a quiet departure.
