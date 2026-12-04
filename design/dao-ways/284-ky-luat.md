# 284 · Kỷ Luật Đạo · *Thiết Luật Bất Di* (Way of Iron Discipline)

> **Category:** `rules` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_ky_luat`
> **Road:** Thiết Luật Lộ (`block_rating` +2.0)
> **Theme stats:** `block_rating`, `accuracy_pct`, `defense_pct`, `timer_resist_pct`, `resist_pct`, `khi_huyet_pct`, `status_resist_pct`, `dao_tam`

## Build directions

1. **Speed-Locked Bastion.** Lock your tempo with `speed_locked` and `delay_immune` to become immune to haste/slow manipulation while stacking massive `block_rating`.
2. **Compounding Sight.** Turn every blocked attack into stacking `accuracy_pct` and `dmg_more`, ensuring your counters never miss.
3. **Vigilant Counter-Flow.** Trigger free counter hits and linh lực recovery whenever you block an incoming strike.

## Facets

### 1. Bất Động (Unshaken Stance)
- **Small:** `block_rating` +1.5 · `defense_pct` +1.0
- **Stat notables:** Như Sơn Nhạc (Like a Mountain): `block_rating` +2.5 · Thiết Bích (Iron Wall): `defense_pct` +2.5 · Thế Đứng Vững (Locked Stance): `block_rating` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Iron-Poised Body (Thiết Thân Bất Động).** Gain +15% block rating and immunity to Slowed Time.
  - Minor: Steadfast (Cứng Cỏi). +10% block rating.
  - Minor: Iron Plate (Giáp Sắt). +10% resist.

### 2. Kiểm Thúc (Self-Restraint)
- **Small:** `accuracy_pct` +1.5 · `dao_tam` +1.0
- **Stat notables:** Ánh Nhìn Bén (Focused Gaze): `accuracy_pct` +2.5 · Tâm Bất Loạn (Disciplined Mind): `dao_tam` +2.0 · Chuẩn Xác Tuyệt Đối (Unerring Aim): `accuracy_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Restraint Sharpens Aim (Kiểm Thúc Thành Chuẩn).** Each blocked attack grants +6% accuracy for 6 s (stacks up to 5 times).
  - Minor: Unwavering Sightline (Mắt Không Chớp). +12% accuracy.
  - Minor: Firm Resolve (Vững Ý). +10% timer resistance.

### 3. Chấn Chỉnh (Iron Formation)
- **Small:** `timer_resist_pct` +1.5 · `status_resist_pct` +1.0
- **Stat notables:** Không Rối Loạn (No Disorder): `timer_resist_pct` +2.5 · Chống Nhiễu Loạn (Resist Disruption): `status_resist_pct` +2.5 · Chỉnh Tề Hàng Ngũ (Closed Ranks): `defense_pct` +1.5, `timer_resist_pct` +1.5
- **Effects:**
  - **Major: Unbreached Discipline (Nghiêm Chỉnh Bất Xâm).** Gain +20% timer resistance and +18% status resistance.
  - Minor: Hold the Clock (Kháng Thời). +12% timer resistance.
  - Minor: Steady Nerves (Kháng Loạn). +10% status resistance.

### 4. Thủ Tiết (Steadfast Vigil)
- **Small:** `khi_huyet_pct` +1.5 · `resist_pct` +1.0
- **Stat notables:** Thân Khí Tráng Kiện (Stalwart Frame): `khi_huyet_pct` +2.5 · Chịu Đựng Bền Bỉ (Iron Endurance): `resist_pct` +2.5 · Thủ Thành Bất Bại (Hold the Post): `khi_huyet_pct` +1.5, `block_rating` +1.5
- **Effects:**
  - **Major: Vigilant Counter (Thủ Tiết Phản Kích).** When you block an attack, deal a free counter hit (once per 2 s).
  - Minor: Thick Vitality (Khí Huyết Dày). +8% heal taken.
  - Minor: Drill Discipline (Luyện Quân Kỷ). Gain +10% formation upkeep efficiency.

### 5. Tiết Chế (Measured Force)
- **Small:** `accuracy_pct` +1.5 · `resist_pct` +1.0
- **Stat notables:** Ra Đòn Có Chừng (Measured Strike): `accuracy_pct` +2.5 · Kìm Nén Sức Mạnh (Tempered Might): `resist_pct` +2.5 · Ổn Định Tuyệt Đối (Iron Balance): `block_rating` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Poised Readiness (Tích Thế Đợi Thời).** When you block an attack, gain +8% damage on your next hit (stacks up to 3 times).
  - Minor: Hardened Guard (Kháng Bền). +8% resist.
  - Minor: Solid Guard (Đỡ Chắc). +8% block rating.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Iron-Locked Poise (Thiết Luật Bất Động)** | keystone | Your speed is locked and immune to delays; gain +30% block rating and +25% accuracy | You cannot evade attacks | Bất Động |
| **Compounding Sight (Nghiêm Minh Nhãn Giới)** | keystone | Each blocked attack grants +6% accuracy and +5% damage for 6 s (up to 5 stacks) | Your basic speed is reduced by 15% | Kiểm Thúc |
| **Unbroken Vigil (Thủ Vững Quân Kỷ)** | keystone | Gain +20% block rating and +20% timer resistance; blocking an attack restores 2% max linh lực | Your evade is reduced by 15% | Thủ Tiết |

## Rivalries & Synergies

- **Rival:** `ky_luat` (*Iron-Locked Poise*) vs `luu_chuyen` (*Ward-to-Spirit Turbine*) — immovable locked stance vs fluid cycling flux.
- **Synergies:** Pairs naturally with shield/block arms Ways and high-defense physical builds.

## World Trial

- **`ev_dao_trial_ky_luat`** (`on_tribulation_end` at `wild`, `sect`, `ruin`): A black iron stele standing unbowed in scorched earth after a thunder tribulation. Offers Glimpse (`ky_luat`), Resonance (+1 tree point), Dao Slip (`ky_luat`), or a quiet departure.
