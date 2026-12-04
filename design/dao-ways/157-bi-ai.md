# 157 · Bi Ai Đạo · *Ai Sầu Tĩnh Thế* (Way of Sorrowful Mercy)

> **Category:** `soul` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_bi_ai`
> **Road:** Bi Ai Lộ (`khi_huyet_pct` +2.0)
> **Theme stats:** `khi_huyet_pct`, `soul_res_pct`, `x_soul`, `healing_pct`, `healing_taken_pct`, `defense_pct`, `status_duration_pct`, `dao_tam`

## Build directions

1. **Mourning Weight.** Apply Weighed and Slackened Soul to attackers, slowing their tempo and reducing their damage.
2. **Sorrowful Retribution.** Return a portion of all damage taken as soul damage and burn enemy linh lực.
3. **Merciful Sustain.** Heal steadily on pulses and convert overhealing into protective ward shields.

## Facets

### 1. Ai Trọng (Weight of Grief)
- **Small:** `defense_pct` +1.5 · `status_duration_pct` +1.5
- **Stat notables:** Nặng Lòng (Heavy Heart): `status_duration_pct` +2.5 · Trầm Mặc (Solemn Stillness): `defense_pct` +2.5 · Áp Lực Bi Ai (Mourning Weight): `defense_pct` +1.5, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Weight of Mourning (Bi Ai Trầm Trọng).** When hit, apply 1 Weighed stack to the attacker for 4 s (once per 1.5 s), slowing their tempo.
  - Minor: Heavy Calm (Trầm Tĩnh). +8% defense.
  - Minor: Lingering Sorrow (Dư Âm Buồn). +12% status duration.

### 2. Từ Bi (Merciful Grace)
- **Small:** `healing_pct` +1.5 · `healing_taken_pct` +1.5
- **Stat notables:** Xoa Dịu (Gentle Balm): `healing_pct` +2.5 · Dưỡng Thương (Quiet Mending): `healing_taken_pct` +2.5 · Lòng Thương Xót (Merciful Heart): `healing_pct` +1.5, `khi_huyet_pct` +1.5
- **Effects:**
  - **Major: Mercy Mends the Wound (Từ Bi Hóa Lệ).** Every 5 s pulse heals 2.5% max health and grants +10% incoming healing for 3 s.
  - Minor: Tears of Renewal (Nước Mắt Hồi Sinh). +10% healing power.
  - Minor: Gentle Draught (Thuốc Đắng Dịu Lòng). +10% healing received.

### 3. Oán Hồn (Sorrowful Retribution)
- **Small:** `x_soul` +1.5 · `soul_res_pct` +1.5
- **Stat notables:** Khóc Than (Lamentation): `x_soul` +2.5 · Thấu Hiểu Đau Thương (Share the Ache): `soul_res_pct` +2.5 · Hồn Ca (Dirge): `x_soul` +1.5, `status_duration_pct` +1.5
- **Effects:**
  - **Major: Sorrowful Retribution (Bi Thương Phản Chấn).** When you take damage, return 20% of it as soul damage and apply 1 Slackened Soul stack for 3 s (once per 1.2 s).
  - Minor: Heavy Sigh (Tiếng Thở Dài). +8% soul damage.
  - Minor: Enduring Spirit (Hồn Kiên Nhẫn). +10% soul resistance.

### 4. Lệ Huyết (Blood and Tears)
- **Small:** `khi_huyet_pct` +1.5 · `healing_taken_pct` +1.5
- **Stat notables:** Huyết Lệ (Crimson Tears): `khi_huyet_pct` +2.5 · Chịu Đựng (Bear the Burden): `defense_pct` +2.0, `khi_huyet_pct` +1.5 · Tâm Bất Oán (Unbitter Heart): `dao_tam` +2.0, `soul_res_pct` +1.5
- **Effects:**
  - **Major: Tears Forged Into Soul (Khóc Huyết Thành Hồn).** For every 15% health missing, gain +8% soul damage and +6% incoming damage dampening.
  - Minor: Enduring Life (Sinh Mệnh Bền Bỉ). +6% max health.
  - Minor: Quiet Vigil (Cầu Siêu Tĩnh Lặng). +4 Dao Heart.

### 5. Tĩnh Thế (Quieting the Strife)
- **Small:** `soul_res_pct` +1.5 · `dao_tam` +1.5
- **Stat notables:** Dứt Tranh Chấp (End the Strife): `soul_res_pct` +2.5 · Bi Mẫn (Compassion): `dao_tam` +2.0, `healing_pct` +1.5 · Ánh Đèn Khuya (Night Vigil): `khi_huyet_pct` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Dirge Quiets the Clash (Vãn Ca Tĩnh Chiến).** Against foes with Weighed or Slackened Soul, you take 12% less damage and heal 1.5% max health on art fired (once per 3 s).
  - Minor: Merciful Aura (Tâm Từ Thiện). +8% healing power.
  - Minor: Restless Peace (An Ủi Vong Linh). +8% shrine & world event fortune.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Heaven and Earth Mourn (Thiên Địa Đồng Bi)** | keystone | Weighed stacks on foes reduce their attack speed by an extra 6% per stack and grant you +10% dampening | Your basic attack speed is reduced by 12% | Ai Trọng |
| **Great Mercy Saves the World (Đại Bi Độ Thế)** | keystone | Overhealing converts 40% of the excess into a ward shield (up to 15% max health) | Your crit chance is reduced by 10% | Từ Bi |
| **Eternal Dirge (Vạn Cổ Bi Ca)** | keystone | Sorrowful Retribution triggers at +35% strength and also burns 2% of the attacker's linh lực | Your direct attack damage is reduced by 12% | Oán Hồn |

## Rivalries & Synergies

- **Rival:** `tin` (*Vow Unto Death*) vs `bi_ai` (*Great Mercy Saves the World*) — fierce vow-forged defiance vs sorrowful mercy.
- **Synergies:** Pairs naturally with healing, soul-reflection, and high-health tank builds.

## World Trial

- **`ev_dao_trial_bi_ai`** (`on_discover` at `shrine`, `ruin`, `village`): An old stone lantern burning with a pale blue flame beside nameless graves. Offers Glimpse (`bi_ai`), Resonance (+1 tree point), Dao Slip (`bi_ai`), or a quiet departure.
