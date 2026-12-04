# 150 · Chiết Đoạn Đạo · *Nhất Đao Đoạn Duyên* (Way of Clean Severance)

> **Category:** `arts` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_chiet_cat`
> **Road:** Chiết Đoạn Lộ (`pierce_pct` +2.0)
> **Theme stats:** `pierce_pct`, `resist_pen_pct`, `accuracy_pct`, `attack_pct`, `art_speed_pct`, `crit_chance_pct`, `timer_resist_pct`, `status_resist_pct`

## Build directions

1. **Buff-Stripping Edge.** Strip enemy buffs on crits and arts, then deal +10% to +15% bonus damage to unbuffed targets.
2. **Channel-Breaking Silence.** Cycle every 3rd–4th art into Silence and Sealed Meridian to lock down caster foes.
3. **Timer & Curse Severance.** Stack timer resistance and cleanse ongoing ticks/debuffs on pulse and crit.

## Facets

### 1. Đoạn Gia (Strip the Buff)
- **Small:** `pierce_pct` +1.5 · `accuracy_pct` +1.5
- **Stat notables:** Tước Khí (Strip the Aura): `pierce_pct` +2.5 · Cắt Dứt (Clean Cut): `accuracy_pct` +2.5 · Phá Hộ (Sever the Guard): `resist_pen_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Buff-Severing Cut (Chiết Pháp Đoạn Gia).** Your critical strikes strip 1 buff from the foe (once per 3 s).
  - Minor: Keen Shears (Lưỡi Kéo Bén). +10% accuracy.
  - Minor: Strike the Seam (Đánh Vào Kẽ Hở). Deal +10% more damage to foes with no active buffs.

### 2. Cắt Mạch (Break the Channel)
- **Small:** `art_speed_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Đoạn Vận (Break the Flow): `art_speed_pct` +2.5 · Ngắt Chiêu (Cut the Art): `resist_pen_pct` +2.5 · Phong Mạch (Seal the Pulse): `crit_chance_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Channel-Breaking Cut (Đoạn Mạch Cấm Pháp).** Every 4th art inflicts Silence for 2 s on the foe.
  - Minor: Decisive Cut (Ra Tay Dứt Khoát). +8% art speed.
  - Minor: Clip the Breath (Khóa Hơi). Your arts apply 1 Heavy Breath stack for 3 s (once per 4 s).

### 3. Tiết Thời (Sever Timers)
- **Small:** `timer_resist_pct` +1.5 · `status_resist_pct` +1.5
- **Stat notables:** Cắt Độc (Sever Poison): `status_resist_pct` +2.5 · Đoạn Hạn (Cut the Timer): `timer_resist_pct` +2.5 · Thanh Tẩy (Clean Edge): `timer_resist_pct` +1.5, `art_speed_pct` +1.5
- **Effects:**
  - **Major: Timer-Severing Poise (Tiết Thời Đoạn Lụy).** Every 4 pulses, cleanse 1 ongoing tick or debuff from yourself.
  - Minor: Unentangled (Không Vướng Bận). +15% timer resistance.
  - Minor: Clean Incision (Nhát Cắt Sạch). +10% status resistance.

### 4. Tinh Chuẩn (Surgical Edge)
- **Small:** `crit_chance_pct` +1.5 · `attack_pct` +1.5
- **Stat notables:** Mũi Kéo Chuẩn (Surgical Tip): `crit_chance_pct` +2.5 · Nhất Kích (Single Cut): `attack_pct` +2.5 · Đoạn Căn (Sever the Root): `accuracy_pct` +1.5, `crit_chance_pct` +1.5
- **Effects:**
  - **Major: Surgical Single Cut (Nhất Đao Tịnh Khí).** Your arts gain +12% critical chance and +12% armor penetration.
  - Minor: Hairline Accuracy (Độ Chính Xác Cao). +6% critical chance.
  - Minor: Prune the Branch (Chiết Cành Tỉa Lá). During herb gathering, clean pruning yields +10% herb growth.

### 5. Ly Trần (Severing Ties)
- **Small:** `attack_pct` +1.5 · `timer_resist_pct` +1.5
- **Stat notables:** Dứt Duyên (Cut Ties): `attack_pct` +2.5 · Tâm Bất Nhiễm (Untainted Mind): `status_resist_pct` +2.5 · Thoát Tục (Clean Departure): `art_speed_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Sever Without Trace (Đoạn Duyên Bất Lưu).** When you cleanse a debuff or strip a buff, gain +12% damage for 3 s (once per 3 s).
  - Minor: Cut the Trail (Cắt Đuôi). +10% escape chance.
  - Minor: No Lingering Debt (Không Lưu Dư). +10% armor penetration.

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **One Cut Severs All Buffs (Nhất Đao Đoạn Pháp)** | keystone | Your arts strip 1 buff from the foe (once per 3 s) and deal +15% more damage if a buff was stripped | Cannot gain buffs from your own arts | Đoạn Gia |
| **Sever the Channel (Đoạn Kinh Tuyệt Mạch)** | keystone | Every 3rd art inflicts Silence for 2 s and Sealed Meridian for 2 s on the foe | Max linh lực is reduced by 12% | Cắt Mạch |
| **Cut Ongoing Timers (Trảm Tục Liễu Duyên)** | keystone | Gain +25% timer resistance; when you land a critical strike, cleanse 1 ongoing tick or debuff from yourself (once per 3 s) | Your own over-time effects deal 25% less damage | Tiết Thời |

## Rivalries & Synergies

- **Rival:** `thi_verse` (*One Word Settles Heaven and Earth*) vs `chiet_cat` (*One Cut Severs All Buffs*) — poetic art-crit crescendo vs surgical buff-stripping severance.
- **Synergies:** Counters buff-stacking, channeling, and DoT-heavy opponents cleanly.

## World Trial

- **`ev_dao_trial_chiet_cat`** (`on_discover` at `herb_valley`, `ruin`, `sect`): A pair of cold silver shears resting on a stone slab amidst strangled spirit-tree vines. Offers Glimpse (`chiet_cat`), Resonance (+1 tree point), Dao Slip (`chiet_cat`), or a quiet departure.
