# 171 · Trung Nghĩa Đạo · *Đan Tâm Chiếu Hãn Thanh* (Way of Loyalty & Honor)

> **Category:** `life` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_trung_nghia`
> **Road:** Nghĩa Đảm Lộ (`companion_power_pct` +2.0)
> **Theme stats:** `companion_power_pct`, `companion_health_pct`, `companion_speed_pct`, `block_rating`, `defense_pct`, `attack_pct`, `dao_tam`, `khi_huyet_pct`

## Build directions

1. **Sworn Companion Vanguard.** Empower companions with +30% power and +20% speed while anchoring the frontline yourself.
2. **Block & Righteous Counter.** Stack block rating so every blocked or absorbed blow heals you and triggers counter free-hits.
3. **Oath Unbroken Until Death.** Below 45–50% HP, lock into Unmoved stance with massive damage dampening and block, refusing retreat.

## Facets

### 1. Đồng Tâm (Shared Heart)
- **Small:** `companion_power_pct` +1.5 · `companion_speed_pct` +1.5
- **Stat notables:** Hợp Lực (United Might): `companion_power_pct` +2.5 · Kề Vai (Shoulder to Shoulder): `companion_speed_pct` +2.5 · Đồng Hành (Shared Stride): `companion_health_pct` +1.5, `companion_power_pct` +1.5
- **Effects:**
  - **Major: Live and Die Together (Đồng Sinh Cộng Tử).** Your companions gain +18% power and +12% speed.
  - Minor: Call and Answer (Hô Ứng). +12% companion power.
  - Minor: Shared Cadence (Giữ Nhịp Chung). +10% companion speed.

### 2. Hộ Chủ (Guardian Oath)
- **Small:** `block_rating` +1.5 · `defense_pct` +1.5
- **Stat notables:** Che Chở (Shield the Ally): `block_rating` +2.5 · Giáp Trung Thành (Loyal Plate): `defense_pct` +2.5 · Hộ Giá (Stand Guard): `block_rating` +1.5, `companion_health_pct` +1.5
- **Effects:**
  - **Major: Loyal Guardian (Trung Thần Hộ Giá).** Gain +15 block; whenever you block an attack, heal 2% max HP (once per 1.5 s).
  - Minor: Take the Blow (Đỡ Đòn). +10 block.
  - Minor: Stand Firm (Vững Vàng). +10% defense.

### 3. Nghĩa Phẫn (Righteous Counter)
- **Small:** `attack_pct` +1.5 · `block_rating` +1.0
- **Stat notables:** Phản Kích (Strike Back): `attack_pct` +2.5 · Không Lùi (Never Yield): `block_rating` +2.0, `attack_pct` +1.0 · Nghĩa Dũng (Righteous Valor): `attack_pct` +1.5, `dao_tam` +1.5
- **Effects:**
  - **Major: Step Up for Honor (Kiến Nghĩa Dũng Vi).** When you are hit, immediately launch a counter hit (0.45 coefficient, once per 1.8 s).
  - Minor: Answer in Kind (Trả Đủ). When you block, deal 10% return damage.
  - Minor: Stern Bearing (Uy Nghiêm). +8% attack.

### 4. Chính Khí (Upright Spirit)
- **Small:** `dao_tam` +1.5 · `attack_pct` +1.0
- **Stat notables:** Hạo Nhiên (Upright Aura): `dao_tam` +2.5 · Quang Minh (Open Duel): `attack_pct` +2.5 · Bất Khuất Tâm (Unbent Spirit): `dao_tam` +1.5, `defense_pct` +1.5
- **Effects:**
  - **Major: Righteous Aura (Hạo Nhiên Chính Khí).** Gain +15% attack and +15% status resist.
  - Minor: Honor Over Gold (Trọng Nghĩa Khinh Tài). Earn +10% goodwill when aiding allies and sect companions.
  - Minor: Straightforward (Chính Trực). +10% resist.

### 5. Thệ Ước (Unbroken Vow)
- **Small:** `khi_huyet_pct` +1.5 · `defense_pct` +1.0
- **Stat notables:** Lời Thề Sắt (Iron Oath): `khi_huyet_pct` +2.5 · Tử Thủ (Hold to the End): `defense_pct` +2.0, `block_rating` +1.0 · Đồng Cam (Share the Burden): `companion_health_pct` +2.0, `dao_tam` +1.0
- **Effects:**
  - **Major: Iron-Blooded Oath (Thiết Huyết Đan Tâm).** While below 50% HP, gain +20 block and +15% attack.
  - Minor: Keep the Word (Giữ Lời). While below 50% HP, gain +12% status resist.
  - Minor: Crimson Vow (Huyết Thệ). On fight start, gain a 6% max HP shield.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Sworn Brothers in Arms (Kết Nghĩa Kim Lan)** | keystone | Gain +30% companion power and +20% companion speed | Your solo evade is reduced by 12% | Đồng Tâm |
| **Righteous Retribution (Nghĩa Phẫn Phản Kích)** | keystone | Whenever you are hit or block, fire a counter hit (0.50 coefficient, once per 1.0 s) that deals +20% more damage | Your evade is reduced by 15% | Nghĩa Phẫn |
| **Oath Unbroken Until Death (Đan Tâm Chiếu Hãn Thanh)** | keystone | While below 45% HP, gain Unmoved status and take 25% less damage | You cannot escape from combat (-100% escape) | Thệ Ước |

## Rivalries & Synergies

- **Rival:** `trung_nghia` (*Righteous Retribution*) vs `hieu_sinh` (*Vow of Non-Slaughter*) — fierce counter-striking retribution versus peaceful refusal of slaughter.
- **Synergies:** Pairs naturally with `tang_thuong` for low-HP resilience or `can_cu` for steady frontline pressure.

## World Trial

- **`ev_dao_trial_trung_nghia`** (`on_arrive` at `town`, `sect`, `ruin`): A chipped stone stele carved with two crossed blades above a nameless vow of shared life and death. Offers Glimpse (`trung_nghia`), Resonance (+1 tree point), Dao Slip (`trung_nghia`), or a quiet departure.
