# 116 · Tụ Bảo Đạo · *Nạp Bách Bảo Khí* (Way of Commerce & Hoards)

> **Category:** `craft` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_tu_bao`
> **Road:** Kim Bảo Lộ (`artifact_power_pct` +2.0)
> **Theme stats:** `artifact_power_pct`, `artifact_attack_pct`, `artifact_defense_pct`, `mission_income_pct`, `co_duyen_pct`, `khi_van`, `ward_efficiency_pct`, `linh_luc_pct`

## Build directions

1. **Opulent Shield-Bank.** Open fights with thick artifact shields that boost damage while active and detonate into linh lực or burst hits when broken.
2. **Treasure Resonance.** Scale artifact power, attack, and Metal stacks through rapid 5-hit cadence.
3. **Merchant Fortune.** Amplify mission income, bargain luck, and fortunate encounters across the world.

## Facets

### 1. Tụ Tài (Gathering Wealth)
- **Small:** `mission_income_pct` +1.5 · `co_duyen_pct` +1.5
- **Stat notables:** Thương Lộ Thông (Open Trade Road): `mission_income_pct` +2.5 · Cơ Duyên Tụ (Fortunate Encounter): `co_duyen_pct` +2.5 · Tính Toán Sắc (Sharp Ledger): `mission_income_pct` +1.5, `khi_van` +1.5
- **Effects:**
  - **Major: Rolling Treasure Flow (Tài Nguyên Cổn Cổn).** At fight start, gain +12% attack and +12% linh lực regeneration for 8 s.
  - Minor: Steady Interest (Lợi Tức). +15% mission income.
  - Minor: Merchant Luck (Duyên Buôn). +10% fortunate encounter chance.

### 2. Bảo Khí (Treasure Resonance)
- **Small:** `artifact_power_pct` +1.5 · `artifact_attack_pct` +1.5
- **Stat notables:** Quang Bảo (Treasure Gleam): `artifact_power_pct` +2.5 · Kiếm Bảo Sắc (Gilded Edge): `artifact_attack_pct` +2.5 · Ngân Khố (Vault Resonance): `artifact_power_pct` +1.5, `ward_efficiency_pct` +1.5
- **Effects:**
  - **Major: Hundred-Treasure Might (Bách Bảo Trợ Uy).** While holding a shield, gain +15% damage more and +10% crit chance.
  - Minor: Treasure Spirit (Linh Bảo). +12% artifact power.
  - Minor: Golden Gleam (Ánh Vàng). +10% artifact attack.

### 3. Kim Giáp (Gilded Ward)
- **Small:** `artifact_defense_pct` +1.5 · `ward_efficiency_pct` +1.5
- **Stat notables:** Giáp Vàng (Gilded Plate): `artifact_defense_pct` +2.5 · Tường Tiền (Coin Rampart): `ward_efficiency_pct` +2.5 · Bảo Thân (Precious Guard): `artifact_defense_pct` +1.5, `linh_luc_pct` +1.5
- **Effects:**
  - **Major: Coin-Shield Reserve (Kim Tiền Hộ Thuẫn).** At fight start, gain a 10% max-health shield for 8 s; when a shield breaks, deal a golden burst hit (`c_trig` 0.45).
  - Minor: Gold Buckler (Lá Chắn Vàng). +10% artifact defense.
  - Minor: Gilded Ward (Tráo Dày). +10% ward efficiency.

### 4. Kim Ngân (Coin-Bank Flow)
- **Small:** `linh_luc_pct` +1.5 · `khi_van` +1.5
- **Stat notables:** Kho Linh Khí (Spirit Vault): `linh_luc_pct` +2.5 · Vận Khí Vượng (Prosperous Qi): `khi_van` +2.5 · Chi Phí Khéo (Clever Spend): `linh_luc_pct` +1.5, `artifact_power_pct` +1.5
- **Effects:**
  - **Major: Hoard-to-Qi Exchange (Tụ Bảo Sinh Linh).** When you fire an art, gain a 3% max-health shield for 4 s and restore 3% max linh lực (once per 3 s).
  - Minor: Vault Satchel (Túi Càn Khôn). +8% max linh lực.
  - Minor: Golden Scales (Cân Vàng). +10% mission rewards and world bargain fortune.

### 5. Thương Đạo (Merchant Leverage)
- **Small:** `co_duyen_pct` +1.5 · `artifact_power_pct` +1.5
- **Stat notables:** Cân Bằng Lợi (Fair Bargain): `co_duyen_pct` +2.0, `mission_income_pct` +1.0 · Bảo Vật Quý (Rare Relic): `artifact_power_pct` +2.5 · Chốt Giao Kèo (Seal the Deal): `artifact_attack_pct` +1.5, `artifact_defense_pct` +1.5
- **Effects:**
  - **Major: Golden Oath Strike (Nhất Nặc Thiên Kim).** Every 5th hit you land deals +20% more damage and grants 1 Metal buff stack.
  - Minor: Shrewd Eye (Khéo Léo). +8% fortunate encounter chance.
  - Minor: Vault Guard (Bảo Kê). +10% artifact defense.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ten Thousand Treasures Converge (Vạn Bảo Quy Tông)** | keystone | While holding a shield, gain +22% damage more; every 5th hit triggers a golden treasure burst (`c_trig` 0.45) | Your status resistance is reduced by 15% | Bảo Khí |
| **Golden Mountain Shield-Bank (Kim Sơn Hộ Thân)** | keystone | At fight start, gain a 14% max-health shield; when a shield breaks, restore 20% max linh lực and gain +20% damage more for 4 s | Your evade is reduced by 10% | Kim Giáp |
| **Golden Sovereign Spend (Nhất Trịch Thiên Kim)** | keystone | When you fire an art while above 50% linh lực, gain a 5% max-health shield and +18% crit chance for 3 s | Art linh lực costs are increased by 12% | Kim Ngân |

## Rivalries & Synergies

- **Rival:** `khoi_loi` (*Substitute Automaton Shell*) vs `tu_bao` (*Ten Thousand Treasures Converge*) — clockwork decoy shell against opulent relic barrage.
- **Synergies:** Pairs naturally with artifact-heavy gear and shield-break counter builds.

## World Trial

- **`ev_dao_trial_tu_bao`** (`on_arrive` at `market`, `sect`, `ruin`): A gleaming two-pan brass balance beside a yellow-silk ledger on an ironwood counter. Offers Glimpse (`tu_bao`), Resonance (+1 tree point), Dao Slip (`tu_bao`), or a quiet departure.
