# 124 · Cộng Sinh Đạo · *Đồng Tâm Cộng Mệnh* (Way of Symbiosis)

> **Category:** `companion` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_cong_sinh`
> **Road:** Cộng Mệnh Lộ (`companion_health_pct` +2.0)
> **Theme stats:** `companion_health_pct`, `companion_power_pct`, `healing_pct`, `healing_taken_pct`, `khi_huyet_pct`, `health_regen_pct`, `linh_luc_regen_pct`, `defense_pct`

## Build directions

1. **Shared Vitality & Shield Overflow.** Turn every heal into defense, companion power, buff stacks, and overflow shields for an unbreakable attrition core.
2. **Mutual Qi & Buff Flow.** Convert buff gains into linh lực recovery and companion speed so your arts and companion cycle together without running dry.
3. **Synchronized Companion Assault.** Fire arts to trigger free companion-assisted Physical strikes that also mend your health.

## Facets

### 1. Đồng Sinh (Shared Vitality)
- **Small:** `khi_huyet_pct` +1.5 · `companion_health_pct` +1.5
- **Stat notables:** Chung Nhịp Tim (Shared Heartbeat): `khi_huyet_pct` +2.5 · Huyết Mạch Liên Thông (Linked Meridians): `companion_health_pct` +2.5 · Sinh Khí Tuần Hoàn (Circulating Vitality): `health_regen_pct` +2.5
- **Effects:**
  - **Major: Shared Life-Pulse (Đồng Sinh Cộng Mệnh).** Whenever you restore health, gain +8% defense and +8% companion power for 4 s (once per 2 s).
  - Minor: Dual Nourishment (Dưỡng Sinh Song Hành). +10% healing power.
  - Minor: Shared Pulse (Mạch Máu Chung). +10% healing received.

### 2. Hỗ Chuyển (Mutual Buff Flow)
- **Small:** `linh_luc_regen_pct` +2.0 · `companion_power_pct` +1.0
- **Stat notables:** Linh Khí Giao Hòa (Harmonized Qi): `linh_luc_regen_pct` +2.5 · Truyền Lực Cho Bạn (Share Strength): `companion_power_pct` +2.5 · Vòng Tuần Hoàn Khí (Qi Circulation): `linh_luc_regen_pct` +1.5, `healing_pct` +1.5
- **Effects:**
  - **Major: One-Heart Qi Transfer (Linh Tê Nhất Thể).** Whenever you gain a buff stack, restore 1.5% max linh lực and grant +6% companion speed for 4 s (once per 2 s).
  - Minor: Shared Spirit Flow (Chia Sẻ Linh Lực). +10% linh lực regeneration.
  - Minor: Synchronized Breath (Hòa Quyện Khí Tức). +8% companion power.

### 3. Liên Kết (Bonded Endurance)
- **Small:** `defense_pct` +1.5 · `companion_health_pct` +1.5
- **Stat notables:** Khiên Chung Một Lòng (Bonded Bulwark): `defense_pct` +2.5 · Bền Bỉ Song Hành (Joint Endurance): `companion_health_pct` +2.0, `defense_pct` +1.0 · Khế Ước Bất Phá (Unbroken Pact): `khi_huyet_pct` +2.0
- **Effects:**
  - **Major: Bonded Guard Pact (Khế Ước Song Thủ).** Every 6 s in combat, gain a 10% max-health shield for 4 s and 1 Earth buff stack.
  - Minor: Resonant Ward (Hộ Thuẫn Cộng Hưởng). +8% defense.
  - Minor: Harmonious Care (Chăm Sóc Linh Thú). Spirit beast feeding and bonding in your abode grants +15% affinity.

### 4. Hòa Hợp (Harmonic Cleansing)
- **Small:** `healing_taken_pct` +1.5 · `health_regen_pct` +1.5
- **Stat notables:** Lọc Độc Cùng Nhau (Mutual Purge): `healing_taken_pct` +2.5 · Hồi Phục Êm Dịu (Gentle Mending): `health_regen_pct` +2.5 · Tâm Giao Thanh Tịnh (Pure Bond): `healing_pct` +2.0
- **Effects:**
  - **Major: Twin-Heart Purification (Song Tâm Tịnh Hóa).** Every 8 s in combat, cleanse 1 debuff from yourself and restore 4% max health.
  - Minor: Linked Sap (Nhựa Sống Liên Kết). +12% health regeneration.
  - Minor: Shared Elixir (Dược Lực Cộng Hưởng). Healing pills restore +10% more health.

### 5. Đồng Công (Synchronized Strike)
- **Small:** `companion_power_pct` +1.5 · `khi_huyet_pct` +1.0
- **Stat notables:** Đánh Cùng Một Nhịp (Strike in Unison): `companion_power_pct` +2.5 · Hiệp Lực Phá Địch (Combined Assault): `companion_power_pct` +1.5, `healing_pct` +1.5 · Sức Mạnh Gắn Kết (Bonded Might): `khi_huyet_pct` +2.0
- **Effects:**
  - **Major: Synchronized Companion Strike (Song Kiếm Hợp Bích).** When you fire an art, trigger a free companion-assisted Physical hit (`c` 0.35, once per 3 s).
  - Minor: Instant Answer (Hô Ứng Tức Thì). +8% companion speed.
  - Minor: Back-to-Back (Tựa Lưng Chiến Đấu). While above 70% health, deal `L5` +10.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Shared-Fate Immortality (Đồng Mệnh Bất Tử)** | keystone | Heal overflow grants a 6% max-health shield (once per 2 s), and every heal grants 1 Wood and 1 Earth buff stack | Your direct critical damage is reduced by 25% | Đồng Sinh |
| **All Arts Harmonized as One (Vạn Pháp Quy Nhất Thể)** | keystone | Every 4 s while you hold at least 2 buff stacks, restore 3% max health, 3% max linh lực, and gain +15% companion power | Your base attack is reduced by 12% (`L2` -12) | Hỗ Chuyển |
| **Unrivaled Symbiosis (Cộng Sinh Vô Song)** | keystone | Gain +25% companion power and +20% healing power; every 3rd art triggers a 0.45 synchronized strike that heals 3% max health | You cannot benefit from solitude bonuses (must fight with a companion) | Đồng Công |

## Rivalries & Synergies

- **Rival:** `cong_sinh` (*Shared-Fate Immortality*) vs `con_bang` (*Ninety-Thousand-Li Sky-Peng*) — steady symbiotic endurance vs extreme abyssal-to-sky polarity.
- **Synergies:** Pairs naturally with healing arts, Earth/Wood buff engines, and durable spirit beasts.

## World Trial

- **`ev_dao_trial_cong_sinh`** (`on_breakthrough` at `herb_valley`, `sect`, `shrine`): Two different spirit-trees beside a clear spring with braided roots sharing sap whenever one withers. Offers Glimpse (`cong_sinh`), Resonance (+1 tree point), Dao Slip (`cong_sinh`), or a gentle departure.
