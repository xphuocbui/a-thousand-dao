# 179 · Cấm Chế Đạo · *Thập Cấm Trấn Pháp* (Way of Forbidden Restrictions)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_cam_che`
> **Road:** Cấm Văn Lộ (`status_duration_pct` +2.0)
> **Theme stats:** `status_duration_pct`, `status_resist_pct`, `accuracy_pct`, `resist_pen_pct`, `formation_power_pct`, `timer_resist_pct`, `defense_pct`, `than_thuc_pct`

## Build directions

1. **Silence & Meridian Lock.** Alternate Silence, Sealed Meridian, and Stagnation to shut down enemy arts and buff engines.
2. **Binding Law-Script.** Pin evasive targets with Bound and Lock while amplifying damage against restricted foes.
3. **Timer Supremacy.** Stack timer resistance and status duration so your restrictions outlast enemy cleanses.

## Facets

### 1. Cấm Ngôn (Silence Seal)
- **Small:** `status_duration_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Khóa Khẩu (Seal the Lips): `status_duration_pct` +2.5 · Điểm Chuẩn (Pin the Seal): `accuracy_pct` +2.5 · Cấm Thuật (Halt the Chant): `resist_pen_pct` +1.5, `status_duration_pct` +1.5
- **Effects:**
  - **Major: Heavenly Silence Seal (Cấm Ngôn Thiên Ấn).** When you fire an art, apply Silence to the foe for 1.5 s (once per 6 s).
  - Minor: Prohibition Glyph (Chữ Cấm). +12% status duration.
  - Minor: Locking Sigil (Khóa Ấn). +10% accuracy.

### 2. Phong Mạch (Meridian Lock)
- **Small:** `resist_pen_pct` +1.5 · `than_thuc_pct` +1.5
- **Stat notables:** Đóng Huyệt (Shut the Gate): `resist_pen_pct` +2.5 · Áp Thần Thức (Soul Pressure): `than_thuc_pct` +2.5 · Ngưng Trệ (Stagnant Flow): `status_duration_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Seal Meridian and Flow (Phong Mạch Trệ Khí).** Every 4 hits apply Sealed Meridian for 2 s and Stagnation for 3 s (once per 5 s).
  - Minor: Choke the Vein (Chặn Khí). +10% resist penetration.
  - Minor: Focus Sense (Định Thức). +8% spirit sense.

### 3. Khóa Thân (Binding Glyph)
- **Small:** `defense_pct` +1.5 · `timer_resist_pct` +1.5
- **Stat notables:** Xích Pháp (Law Shackles): `defense_pct` +2.5 · Kháng Chế (Resist Restraint): `timer_resist_pct` +2.5 · Trọng Ấn (Heavy Seal): `status_resist_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Bind the Shadow (Khóa Thân Định Ảnh).** Your hits apply Bound for 2.5 s (once per 4 s) and reduce the foe's evade by 12%.
  - Minor: Hold Fast (Giữ Chặt). +10% lock.
  - Minor: Anchored (Thân Vững). +10% defense.

### 4. Trấn Áp (Suppressing Decree)
- **Small:** `status_resist_pct` +1.5 · `timer_resist_pct` +1.5
- **Stat notables:** Bất Động Lệnh (Stillness Decree): `timer_resist_pct` +2.5 · Miễn Cấm (Counter-Seal): `status_resist_pct` +2.5 · Trấn Trận (Anchor Formation): `formation_power_pct` +2.5
- **Effects:**
  - **Major: Counter-Suppression (Cấm Chế Phản Áp).** When the foe fires an art, slow their art speed by 15% for 3 s (once per 4 s).
  - Minor: Seal Resistance (Kháng Phong). +10% timer resistance.
  - Minor: Restriction Array (Cấm Trận). +10% formation power.

### 5. Pháp Văn (Restriction Script)
- **Small:** `formation_power_pct` +1.5 · `status_duration_pct` +1.5
- **Stat notables:** Khắc Văn (Carve the Decree): `formation_power_pct` +2.5 · Liên Hoàn Ấn (Chained Seals): `status_duration_pct` +2.5 · Thấu Cấm (Piercing Decree): `resist_pen_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Stacking Law-Script (Cấm Văn Tích Tầng).** Each hit against a silenced, bound, or meridian-sealed foe deals +16% damage.
  - Minor: Fleet Sigil (Bút Pháp Tốc). +10% status application chance.
  - Minor: Formation Etching (Khắc Trận Đồ). +10% formation power in world arrays.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Heavenly Seal of Ten Prohibitions (Thập Cấm Thiên Ấn)** | keystone | Every 6 s, apply Silence (1.5 s) and Sealed Meridian (2 s) to the foe simultaneously | Your own art cooldowns are 12% slower | Cấm Ngôn |
| **Nine-Meridian Absolute Lock (Cửu Mạch Tuyệt Phong)** | keystone | Foes afflicted by Sealed Meridian or Bound take +24% more damage from your hits and cannot gain elemental buffs | Your direct basic attack speed is reduced by 15% | Phong Mạch |
| **Immutable Law-Script Suppression (Pháp Văn Trấn Thế)** | keystone | Your restriction statuses last 35% longer and gain +25% timer resistance | You deal 15% less critical damage | Pháp Văn |

## Rivalries & Synergies

- **Rival:** `cam_che` (*Heavenly Seal of Ten Prohibitions*) vs `luc` (*Absolute Force Breaks All Tricks*) — intricate law-seal restrictions vs raw force that ignores all tricks.
- **Synergies:** Pairs with formation, seal, and control-heavy spirit-sense builds.

## World Trial

- **`ev_dao_trial_cam_che`** (`on_arrive` at `ruin`, `sect`, `secret_realm`): A stone archway covered in ancient restriction glyphs that silence all ambient qi. Offers Glimpse (`cam_che`), Resonance (+1 tree point), Dao Slip (`cam_che`), or walking around it.
