# 297 · Tưởng Niệm Đạo · *Cố Nhân Dư Ý* (Way of Ancestral Remembrance)

> **Category:** `soul` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_tuong_niem`
> **Road:** Tưởng Niệm Lộ (`x_soul` +2.0)
> **Theme stats:** `x_soul`, `than_thuc_pct`, `soul_res_pct`, `crit_chance_pct`, `crit_damage_pct`, `linh_luc_pct`, `tam_ma_resist_pct`, `art_speed_pct`

## Build directions

1. **Echoes of Memory.** Every time you are hit or fire an art, gain 1 Memory stack (cap 12, once per 1 s); each stack grants +2.5% soul damage.
2. **Ancestral Intent.** At 8 or more Memory stacks, your soul hits gain +20% crit damage and trigger a radiant soul echo (c_trig 0.3, once per 2 s).
3. **Etched Reminiscence.** Your crits inflict 1 Slackened Soul stack for 3 s (once per 1.5 s) and restore 1.5% max linh lực.

## Facets

### 1. Ký Ức Ảnh (Echoes of Memory)
- **Small:** `x_soul` +2.0 · `than_thuc_pct` +2.0
- **Stat notables:** Dư Ảnh Cổ (Ancient Echo): `x_soul` +3.5 · Thần Thức Sâu (Deep Recall): `than_thuc_pct` +3.5 · Niệm Không Phai (Unfading Trace): `x_soul` +2.5, `linh_luc_pct` +2.0
- **Effects:**
  - **Major: Tích Niệm Thành Quang (Memories Gather into Light).** Every time you are hit or fire an art, gain 1 Memory stack (cap 12, once per 1 s); each stack grants +2.5% soul damage.
  - Minor: Dấu Xưa (Old Trace). +10% soul damage.
  - Minor: Nhớ Rõ (Clear Recall). +10% thần thức.

### 2. Tiên Hiền Ý (Ancestral Intent)
- **Small:** `crit_chance_pct` +2.0 · `crit_damage_pct` +1.5
- **Stat notables:** Ý Xưa Sáng Rõ (Radiant Legacy): `crit_chance_pct` +2.5 · Kiếm Ý Cổ Nhân (Forebear Edge): `crit_damage_pct` +2.5 · Hào Quang Nhớ Lại (Recalled Glory): `x_soul` +2.0, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Tiên Hiền Giáng Ảnh (Ancestral Radiance).** At 8 or more Memory stacks, your soul hits gain +20% crit damage and trigger a radiant soul echo (c_trig 0.3, once per 2 s).
  - Minor: Tia Sáng Cũ (Old Spark). +5% crit chance.
  - Minor: Ánh Ký Ức (Memory Gleam). +14% crit damage.

### 3. Hoài Niệm Khắc (Etched Reminiscence)
- **Small:** `art_speed_pct` +2.0 · `linh_luc_pct` +1.5
- **Stat notables:** Nhịp Xưa (Old Cadence): `art_speed_pct` +2.5 · Nguồn Cũ (Ancient Well): `linh_luc_pct` +2.5 · Thuận Nhịp Niệm (Flowing Memory): `art_speed_pct` +2.0, `than_thuc_pct` +1.5
- **Effects:**
  - **Major: Khắc Cốt Minh Tâm (Etched in Heart and Bone).** Your crits inflict 1 Slackened Soul stack for 3 s (once per 1.5 s) and restore 1.5% max linh lực.
  - Minor: Nhắc Nhớ (Gentle Reminder). +8% art speed.
  - Minor: Đọc Bia Cổ (Read Ancient Steles). +10% cơ duyên.

### 4. Tĩnh Tâm Dư (Serene Vigil)
- **Small:** `soul_res_pct` +2.0 · `tam_ma_resist_pct` +2.0
- **Stat notables:** Giữ Hồn Xưa (Keep the Old Soul): `soul_res_pct` +3.0 · Không Loạn Tâm (Unclouded Mind): `tam_ma_resist_pct` +3.5 · Lắng Lòng (Quiet Vigil): `soul_res_pct` +2.0, `x_soul` +2.0
- **Effects:**
  - **Major: Thủ Hồn Bất Vong (Unforgotten Soul Guard).** Every 5 s, gain +4% soul resistance per 4 Memory stacks held and cleanse 1 debuff.
  - Minor: Hồn Định (Memory-Anchored Soul). +10% soul resistance.
  - Minor: Thanh Niệm (Pure Remembrance). +12% heart demon resistance.

### 5. Vĩnh Hằng Chứng (Eternal Witness)
- **Small:** `x_soul` +2.0 · `than_thuc_pct` +2.0
- **Stat notables:** Chứng Kiến Muôn Đời (Witness of Ages): `x_soul` +3.0 · Tâm Ấn Sâu (Deep Soul Seal): `than_thuc_pct` +3.0 · Sáng Mãi Không Tắt (Undying Lantern): `crit_damage_pct` +2.0, `soul_res_pct` +2.0
- **Effects:**
  - **Major: Vạn Cổ Minh Chứng (Eternal Witness).** After 12 s in combat, gain +20% soul damage and +12% art speed for the rest of the fight.
  - Minor: Lưu Niệm (Keep the Memory). +8% thần thức.
  - Minor: Tưởng Niệm Tiên Sư (Honor the Forebears). +4% cultivation speed.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Cố Nhân Hiện Ảnh (Radiant Return of the Forebears)** | keystone | At 12 Memory stacks, consume all stacks on your next art to unleash a massive soul echo (c_trig 0.85) that ignores 30% soul resistance. | You deal 15% less physical damage | Ký Ức Ảnh |
| **Bất Diệt Niệm Quang (Undying Memory Radiance)** | keystone | Each Memory stack also grants +1.5% crit chance and +2% crit damage. | Your max health is reduced by 12% | Tiên Hiền Ý |
| **Tâm Hồn Bất Vong (Soul That Cannot Fade)** | keystone | Once per fight, refuse defeat, heal 20% max health, and gain 12 Memory stacks immediately. | Your healing taken from pills and external sources is reduced by 20% | Tĩnh Tâm Dư |

## Rivalries & Synergies

- **Rival:** `tuong_niem` (*Radiant Return of the Forebears*) vs `van_co` (*Immortal Evergreen Body*).
- **Synergies:** Outlast early exchanges to unleash devastating late-fight soul echoes.

## World Trial

- **`ev_dao_trial_tuong_niem`** (`on_discover` at `ruin`, `sect`, `graveyard`): Đèn Hồn không tắt trước bia Tiên Hiền. Offers Glimpse (`tuong_niem`), Resonance (+1 tree point), Dao Slip (`tuong_niem`), or a quiet departure.
