# 152 · Ngâm Vịnh Đạo · *Phạn Âm Tịnh Khí* (Way of Sacred Mantras)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_ngam_chant`
> **Road:** Phạn Âm Lộ (`art_cost_pct` +2.0)
> **Theme stats:** `art_cost_pct`, `linh_luc_regen_pct`, `linh_luc_pct`, `art_speed_pct`, `status_resist_pct`, `soul_res_pct`, `tam_ma_resist_pct`, `cast_ward_duration_pct`

## Build directions

1. **Cadence Economy.** Build 5 Cadence stacks through rhythmic art casts to slash art linh lực costs and sustain continuous casting.
2. **Tempo Quieting.** Punish enemy art casts with Heavy Breath and Silence, dampening incoming spell pressure.
3. **Chanted Ward.** Layer cast ward shields on every 3rd art to gain cast speed and status resistance.

## Facets

### 1. Thanh Ngâm (Clear Cadence)
- **Small:** `art_cost_pct` +1.5 · `linh_luc_regen_pct` +1.5
- **Stat notables:** Điều Tức (Steady Breath): `linh_luc_regen_pct` +2.5 · Tĩnh Khẩu (Measured Chant): `art_cost_pct` +2.5 · Hòa Vận (Harmonic Meter): `art_cost_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Continuous Mantra Cadence (Liên Thanh Tụng Chú).** Each art fired adds 1 Cadence stack (cap 5), granting +3% art cost reduction and +4% linh lực regen per stack.
  - Minor: Light Chant (Nhịp Chú Nhẹ). +6% art cost reduction.
  - Minor: Long Breath (Hơi Thở Dài). +8% linh lực regeneration.

### 2. Tĩnh Âm (Quieting Tone)
- **Small:** `status_resist_pct` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Trầm Âm (Deep Resonance): `soul_res_pct` +2.5 · Át Tạp Âm (Silence Noise): `status_resist_pct` +2.5 · Định Thần Khúc (Mind-Settling Verse): `soul_res_pct` +1.5, `tam_ma_resist_pct` +1.5
- **Effects:**
  - **Major: Quieting Mantra (Phạn Âm Tức Nộ).** When the foe fires an art, apply 1 Heavy Breath stack for 4 s and reduce incoming damage for 1.5 s (once per 3 s).
  - Minor: Resist Disruption (Kháng Nhiễu). +10% status resistance.
  - Minor: Chanted Seclusion (Tâm Tĩnh Tu Hành). +10% heart demon resistance.

### 3. Huyền Vịnh (Mystic Recitation)
- **Small:** `art_speed_pct` +1.5 · `linh_luc_pct` +1.5
- **Stat notables:** Khẩu Quyết (Spoken Formula): `art_speed_pct` +2.5 · Âm Tụ Khí (Sound Gathers Qi): `linh_luc_pct` +2.5 · Ngâm Vang (Echoing Verse): `art_speed_pct` +1.5, `cast_ward_duration_pct` +2.0
- **Effects:**
  - **Major: Unending Echo (Dư Âm Bất Tuyệt).** Every 4 s pulse restores 2.5% max linh lực and cleanses 1 debuff if you have at least 2 Cadence stacks.
  - Minor: Swift Verse (Đọc Nhanh). +7% art speed.
  - Minor: Chanted Ward (Hộ Tráo Khúc). +15% cast ward duration.

### 4. Hộ Chú (Protective Incantation)
- **Small:** `cast_ward_duration_pct` +2.0 · `soul_res_pct` +1.0
- **Stat notables:** Kim Chung Chú (Golden Bell Verse): `cast_ward_duration_pct` +3.0 · Tịnh Tâm Âm (Pure Mind Tone): `soul_res_pct` +2.5 · Hộ Pháp Ngâm (Guardian Chant): `status_resist_pct` +1.5, `linh_luc_regen_pct` +1.5
- **Effects:**
  - **Major: Mantra Ward (Chú Hộ Linh Đài).** Every 3rd art you fire grants a ward shield equal to 6% max health for 4 s.
  - Minor: Soul-Calming Note (Tịnh Hồn Âm). +10% soul resistance.
  - Minor: Scripture Vigour (Tụng Kinh Dưỡng Thần). +3% breakthrough success chance.

### 5. Cộng Minh (Harmonic Resonance)
- **Small:** `linh_luc_pct` +1.5 · `art_cost_pct` +1.5
- **Stat notables:** Đại Hồng Chung (Great Bell): `linh_luc_pct` +2.5 · Vô Tận Vịnh (Endless Stanza): `art_cost_pct` +2.0, `linh_luc_regen_pct` +1.5 · Tâm Âm Hợp Nhất (Mind-Voice Unity): `tam_ma_resist_pct` +2.0, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Resonant Bell Strike (Chuông Vang Chấn Hồn).** Your arts deal +12% more damage while above 50% linh lực and apply 1 Silence stack for 1.5 s (once per 6 s).
  - Minor: Full Reservoir (Đầy Khí Đạo). +8% max linh lực.
  - Minor: Clear Qi Flow (Âm Khí Thông Suốt). +10% incoming linh lực regeneration.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ten Thousand Mantras Return (Vạn Chú Quy Nguyên)** | keystone | At 5 Cadence stacks, your next art costs 35% less linh lực and restores 4% max health | Basic attack damage is reduced by 15% | Thanh Ngâm |
| **Quieting Tone Subdues Demons (Tĩnh Âm Trấn Ma)** | keystone | Foes afflicted by Heavy Breath or Silence deal 14% less art damage to you | Your crit multiplier is reduced by 20% | Tĩnh Âm |
| **Undying Mantra Wheel (Bất Diệt Phạn Luân)** | keystone | While protected by a ward shield, gain +15% art speed and +12% status resistance | Evade chance is reduced by 10% | Hộ Chú |

## Rivalries & Synergies

- **Rival:** `khat_seal` (*Five Seals Become One*) vs `ngam_chant` (*Ten Thousand Mantras Return*) — aggressive seal detonation vs serene mantra economy.
- **Synergies:** Pairs naturally with ward-shield, high-linh-lực, and sustained art-caster builds.

## World Trial

- **`ev_dao_trial_ngam_chant`** (`on_arrive` at `sect`, `shrine`, `mountain`): A resonant bronze bell echoing with ancient mantra rhythms. Offers Glimpse (`ngam_chant`), Resonance (+1 tree point), Dao Slip (`ngam_chant`), or a quiet departure.
