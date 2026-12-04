# 223 · Huyền Giáp Đạo · *Huyền Quy Trấn Giáp* (Way of Xuanwu Plate)

> **Category:** `defense` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_vo_giap`
> **Road:** Trọng Giáp Lộ (`defense_pct` +2.5)
> **Theme stats:** `defense_pct`, `block_rating`, `body_shield_pct`, `resist_pct`, `khi_huyet_pct`, `status_resist_pct`, `healing_taken_pct`, `attack_pct`

## Build directions

1. **Alpha-Burst Dampening.** Layer shields and Xuanwu Plate Brace to cap single-hit bursts at 16% max health while stacking damage dampening.
2. **Thorny Guard Reprisal.** Reflect incoming damage and trigger Bleed/thorny counter strikes on both hits taken and successful blocks.
3. **Immovable Mountain.** Anchor in place with knockback immunity, high block rating, and escalating resistances below 60% health.

## Facets

### 1. Giáp Khôi (Articulated Plate)
- **Small:** `defense_pct` +1.5 · `khi_huyet_pct` +1.5
- **Stat notables:** Trọng Khôi (Heavy Helm): `defense_pct` +2.5 · Hộ Tâm Kính (Heart-Mirror Plate): `khi_huyet_pct` +2.5 · Liên Giáp (Linked Lamellar): `defense_pct` +1.5, `resist_pct` +1.5
- **Effects:**
  - **Major: Xuanwu Plate Brace (Huyền Giáp Hộ Thân).** When hit, gain +14% damage dampening for 3 s (once per 5 s).
  - Minor: Thick Lamellar (Giáp Dày). +10% damage dampening.
  - Minor: Padded Lining (Đệm Bông). +8% all resistances.

### 2. Gai Thủ (Thorny Guard)
- **Small:** `block_rating` +1.5 · `attack_pct` +1.5
- **Stat notables:** Gai Vai (Shoulder Spikes): `attack_pct` +2.0, `block_rating` +1.5 · Giáp Gai (Barbed Plate): `block_rating` +2.5 · Phản Chấn (Recoil Edge): `defense_pct` +1.5, `attack_pct` +1.5
- **Effects:**
  - **Major: Barbed Plate Reprisal (Bách Thích Phản Giáp).** When hit, reflect 25% of incoming damage and inflict 1 Bleed stack for 3 s (once per 1.5 s).
  - Minor: Iron Thorn (Mũi Gai Sắt). When you block, deal 15% return damage (once per 1 s).
  - Minor: Forged Barb (Rèn Gai). +8% attack.

### 3. Khớp Luyện (Forged Joints)
- **Small:** `block_rating` +1.5 · `body_shield_pct` +1.5
- **Stat notables:** Khớp Linh Hoạt (Articulated Joint): `block_rating` +2.5 · Lớp Lót Khí (Qi-Lined Joint): `body_shield_pct` +2.5 · Chốt Khóa (Locking Pin): `block_rating` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Articulated Joint Parry (Khớp Giáp Đỡ Đòn).** Every time you block, gain a 4% max-health shield for 4 s (once per 3 s).
  - Minor: Joint Lock (Khóa Khớp). +12 block rating.
  - Minor: Plate Maintenance (Bảo Dưỡng Giáp). +10% artifact defense during expeditions.

### 4. Huyền Quy (Xuanwu Shell)
- **Small:** `resist_pct` +1.5 · `body_shield_pct` +1.5
- **Stat notables:** Mai Đen (Black Carapace): `resist_pct` +2.5 · Khí Tráo (Shell Ward): `body_shield_pct` +2.5 · Hàn Giáp (Cold Iron): `resist_pct` +1.5, `healing_taken_pct` +1.5
- **Effects:**
  - **Major: Xuanwu Shell Dome (Huyền Quy Tráo Ảnh).** On fight start and every 10 s, gain a 7% max-health shield for 5 s and 1 Earth buff stack.
  - Minor: Hardened Shell (Vỏ Cứng). +10% ward efficiency.
  - Minor: Still Plate (Tĩnh Giáp). +10% tick block.

### 5. Sơn Nhạc (Mountain Stance)
- **Small:** `status_resist_pct` +1.5 · `khi_huyet_pct` +1.5
- **Stat notables:** Chân Đứng Vững (Planted Greaves): `status_resist_pct` +2.5 · Cốt Trọng (Heavy Frame): `khi_huyet_pct` +2.5 · Bất Chuyển (Unyielding): `defense_pct` +1.5, `status_resist_pct` +1.5
- **Effects:**
  - **Major: Mountain Plate Stance (Sơn Nhạc Bất Di).** You cannot be knocked back; gain +12% status resistance and +8% healing taken.
  - Minor: Iron Anchor (Trụ Đứng). +10% status resistance.
  - Minor: Plate Pulse (Hộ Mạch). +10% healing taken.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ironclad Xuanwu Bastion (Huyền Giáp Trấn Hư)** | keystone | While shielded, a single hit cannot deal more than 16% of your max health and you gain +12% damage dampening | Reduces evade by 10% | Giáp Khôi |
| **Hundred-Thorn Plate Counter (Bách Thích Trọng Giáp)** | keystone | Whenever you are hit or block, reflect 35% of incoming damage and unleash a thorny counter strike (`c_trig` 0.35, once per 1.2 s) | Reduces art speed by 8% | Gai Thủ |
| **Immovable Xuanwu Mountain (Huyền Quy Sơn Nhạc)** | keystone | While below 60% health, gain +20% all resistances, +20 block rating, and immunity to knockback | Cannot evade while below 60% health | Sơn Nhạc |

## Rivalries & Synergies

- **Rival:** `vo_giap` (*Ironclad Xuanwu Bastion*) vs `chi_paper` (*Ten-Thousand Folded Paper Soldiers*) and `phien_thuyen` (*Gale-Winged Spirit Sail*) — immovable heavy plate vs nimble evasion.
- **Synergies:** Pairs with Earth-elemental wards, block-counter arms Ways, and high max-health builds.

## World Trial

- **`ev_dao_trial_vo_giap`** (`on_discover` at `ruin`, `mountain`, `sect`): A suit of dark articulated Xuanwu plate before an ancient stone chamber. Offers Glimpse (`vo_giap`), Resonance (+1 tree point), Dao Slip (`vo_giap`), or a quiet departure.
