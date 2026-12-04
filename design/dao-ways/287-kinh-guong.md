# 287 · Kính Đạo · *Linh Kính Phản Chiếu* (Way of the Spirit Mirror)

> **Category:** `defense` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_kinh_guong`
> **Road:** Ngân Kính Lộ (`resist_pct` +2.0)
> **Theme stats:** `resist_pct`, `defense_pct`, `soul_res_pct`, `block_rating`, `status_resist_pct`, `evade_pct`, `ward_efficiency_pct`, `body_shield_pct`

## Build directions

1. **First-Hit Reflection.** Stack `reflect_first` charges and shield-backed resist to bounce opening bursts back onto attackers.
2. **Crit-Echo Rebound.** Punish high-crit opponents by returning spirit damage, restoring linh lực, and blinding them whenever they land a critical strike.
3. **Curse & Soul Mirroring.** Pair curse/soul reflection with pulse cleansing and mirror decoys to turn debuff-heavy foes against themselves.

## Facets

### 1. Kính Diện (Mirror Face)
- **Small:** `resist_pct` +1.5 · `defense_pct` +1.5
- **Stat notables:** Mặt Bạc (Silvered Plane): `resist_pct` +2.5 · Khung Ngọc (Jade Bevel): `defense_pct` +2.5 · Ánh Gương (Mirror Sheen): `resist_pct` +1.5, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: First-Light Mirror (Sơ Quang Phản Kính).** Gain +1 first-hit reflection charge, and +12% resist while holding a shield.
  - Minor: Polished Surface (Đánh Bóng Mặt Kính). +10% resist.
  - Minor: Silvered Backing (Lưng Kính Bạc). +12 block rating.

### 2. Phản Chiếu (Crit Rebound)
- **Small:** `block_rating` +2.0 · `ward_efficiency_pct` +1.5
- **Stat notables:** Đáp Đòn (Echoing Glass): `block_rating` +3.0 · Hộ Quang (Ward Sheen): `ward_efficiency_pct` +2.5 · Gương Dày (Thickened Pane): `defense_pct` +1.5, `block_rating` +2.0
- **Effects:**
  - **Major: Crit-Echo Glass (Phản Bạo Linh Kính).** When struck by a critical hit, return 28% of the damage as spirit damage and restore 6% max linh lực (once per 2 s).
  - Minor: Shatter Glint (Mảnh Gương Chói). When hit by a critical strike, apply 1 Blinded stack for 3 s (once per 2 s).
  - Minor: Hardened Bevel (Viền Kính Cứng). At fight start, gain a 10% max health shield.

### 3. Hoàn Chú (Curse Rebound)
- **Small:** `soul_res_pct` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Kính Tịnh (Clear Reflection): `status_resist_pct` +2.5 · Hồn Kính (Soul Glass): `soul_res_pct` +2.5 · Tâm Không Vẩn (Untainted Pane): `soul_res_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Curse-Turning Mirror (Chuyển Chú Bảo Kính).** Reflect 25% of incoming curse and soul effects back to the caster.
  - Minor: Clear Glass (Gương Trong). +12% status resistance.
  - Minor: Calm Mirror (Tâm Tĩnh Kính). +10% soul resistance.

### 4. Ảo Ảnh (Mirage Double)
- **Small:** `evade_pct` +1.5 · `body_shield_pct` +1.5
- **Stat notables:** Ảnh Lệch (Refracted Step): `evade_pct` +2.5 · Kính Thân (Glass Body): `body_shield_pct` +2.5 · Song Ảnh (Twin Reflection): `evade_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Mirror Mirage (Kính Hoa Thủy Nguyệt).** At fight start, conjure 1 mirror decoy to absorb an incoming blow.
  - Minor: Refracted Stride (Bước Chiết Quang). +6% evade.
  - Minor: Mirror Parley (Ánh Kính Đàm Đạo). Read intentions clearly in social encounters (+8% social rapport).

### 5. Tâm Kính (Still Heart Mirror)
- **Small:** `resist_pct` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Thủy Kính (Still-Water Glass): `soul_res_pct` +2.0, `status_resist_pct` +1.5 · Ngân Tâm (Silver Heart): `resist_pct` +2.5 · Kính Hộ Thân (Ward Glass): `body_shield_pct` +2.0, `defense_pct` +1.5
- **Effects:**
  - **Major: Unclouded Heart-Mirror (Tâm Kính Vô Trần).** Whenever you block an attack, restore 2.5% max health and gain a 4% max health shield (once per 2 s).
  - Minor: Still-Water Mirror (Mặt Nước Lặng). +12% timer resistance.
  - Minor: True Image (Soi Chân Tướng). +10% accuracy.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ten-Thousand-Facet Mirror (Vạn Diện Linh Kính)** | keystone | Gain +2 first-hit reflection charges and +30% return damage | Evade reduced by 12% | Kính Diện |
| **Twin-Mirror Shatter Rebound (Song Kính Phản Sát)** | keystone | When struck by a critical hit, return 45% damage as spirit damage and apply 2 Blinded stacks (once per 1.5 s) | Healing taken reduced by 15% | Phản Chiếu |
| **Pure Heart Curse-Mirror (Tịnh Tâm Hoàn Chú Kính)** | keystone | Gain +35% curse reflection and +35% soul reflection, and cleanse 1 debuff on pulse every 4 s | Direct damage dealt reduced by 10% | Hoàn Chú |

## Rivalries & Synergies

- **Rival:** `kinh_guong` (*Ten-Thousand-Facet Mirror*) vs `van_kiep` (*Heaven-Devouring Self-Bolt*) — reflective stillness vs reckless self-lightning aggression.
- **Synergies:** Pairs naturally with shield-heavy defense Ways and block-focused counter builds.

## World Trial

- **`ev_dao_trial_kinh_guong`** (`on_discover` at `ruin`, `secret_realm`, `sect`): A white-silver mirror on a stone plinth in a crumbling hall. Offers Glimpse (`kinh_guong`), Resonance (+1 tree point), Dao Slip (`kinh_guong`), or a quiet departure.
