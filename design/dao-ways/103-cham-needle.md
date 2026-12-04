# 103 · Châm Đạo · *Linh Châm Xuyên Huyệt* (Way of the Spirit Needle)

> **Category:** `arms` · **Gating:** Open (`req={}`) · **Silhouette:** `sil_cham_needle`
> **Road:** Ngân Châm Lộ (`basic_speed_pct` +2.0)
> **Theme stats:** `basic_speed_pct`, `art_speed_pct`, `accuracy_pct`, `pierce_pct`, `resist_pen_pct`, `crit_chance_pct`, `attack_pct`, `evade_pct`

## Build directions

1. **Acupoint Threading.** Build 7 Acupoint stacks through rapid basic hits, then burst them to inflict Sealed Meridian and +25% hit damage.
2. **Ward-Piercing Seam.** Stack ward bypass and armor penetration to slice straight through layered bastion shields and block-heavy tanks.
3. **Needle-Rain Evasion.** Pair high evade and basic speed with counter micro-hits triggered on evading or firing arts.

## Facets

### 1. Tế Châm (Hair-Fine Needle)
- **Small:** `basic_speed_pct` +1.5 · `accuracy_pct` +1.0
- **Stat notables:** Ngân Ti (Silver Thread): `basic_speed_pct` +2.5 · Định Chuẩn (Steady Eye): `accuracy_pct` +2.5 · Khinh Tiễn (Feather Dart): `basic_speed_pct` +1.5, `evade_pct` +1.5
- **Effects:**
  - **Major: Rapid Needle Flurry (Liên Châm Tốc Ảnh).** Every 4 hits you land grant +8% basic speed for 4 s (stacks up to 3 times).
  - Minor: Fine Tip (Mũi Kim Nhỏ). +10% basic speed while above 60% linh lực.
  - Minor: Silent Needle (Châm Không Thanh). +12% accuracy.

### 2. Điểm Huyệt (Acupoint Strike)
- **Small:** `pierce_pct` +1.5 · `resist_pen_pct` +1.5
- **Stat notables:** Mở Huyệt (Open the Point): `pierce_pct` +2.5 · Thông Kinh (Clear the Meridian): `resist_pen_pct` +2.5 · Án Mạch (Press the Pulse): `accuracy_pct` +1.5, `pierce_pct` +1.5
- **Effects:**
  - **Major: Seven-Point Meridian Needle (Kinh Lạc Thất Châm).** Each hit adds 1 Acupoint stack (cap 7); at 7 stacks, consume them to apply Sealed Meridian for 2 s and deal +25% damage on that hit.
  - Minor: Pin the Point (Định Huyệt). Your hits apply 1 Snared stack for 3 s (once per 1.5 s).
  - Minor: Meridian Gap (Khe Hở Kinh Mạch). +8% pierce.

### 3. Xuyên Giáp (Piercing the Seam)
- **Small:** `resist_pen_pct` +1.5 · `attack_pct` +1.0
- **Stat notables:** Thấu Cốt (Through the Bone): `resist_pen_pct` +2.5 · Xuyên Tráo (Through the Ward): `pierce_pct` +2.5 · Châm Phá (Needle Breach): `attack_pct` +1.5, `resist_pen_pct` +1.5
- **Effects:**
  - **Major: Cloud-Piercing Needle (Xuyên Vân Phá Tráo).** Your hits gain +18% bypass against ward shields and +12% armor penetration.
  - Minor: Needle Seam (Đâm Khe). Your crits apply 1 Sundered stack for 4 s (once per 1 s).
  - Minor: Slip the Plate (Lách Giáp). +10% armor penetration.

### 4. Dẫn Tuyến (Spirit Threading)
- **Small:** `art_speed_pct` +1.5 · `crit_chance_pct` +1.0
- **Stat notables:** Chỉ Vàng (Golden Thread): `art_speed_pct` +2.5 · Khâu Hồn (Stitch the Shadow): `crit_chance_pct` +2.0 · Liên Tuyến (Linked Thread): `art_speed_pct` +1.5, `basic_speed_pct` +1.5
- **Effects:**
  - **Major: Linked Needle Thread (Kim Tuyến Liên Hoàn).** When you fire an art, fire a free needle micro-hit (`c_trig` 0.35) if you landed at least 3 hits since your last art.
  - Minor: Gossamer Line (Dây Tơ Mỏng). +8% art speed.
  - Minor: Embroidered Intent (Thêu Ý). During herb gathering, spot fine roots more easily (+10% herb growth).

### 5. Phi Châm (Flying Needle)
- **Small:** `evade_pct` +1.5 · `basic_speed_pct` +1.0
- **Stat notables:** Ảnh Châm (Shadow Needle): `evade_pct` +2.5 · Tật Ảnh (Swift Flick): `basic_speed_pct` +2.0, `crit_chance_pct` +1.0 · Vô Thanh (Soundless Flight): `evade_pct` +1.5, `accuracy_pct` +1.5
- **Effects:**
  - **Major: Needle Rain (Vũ Châm Tán Ảnh).** When you evade an attack, immediately loose a counter needle hit (`c_trig` 0.4, once per 1 s).
  - Minor: Side-Step (Nghiêng Mình). +5% evade.
  - Minor: Light Wrist (Nhẹ Tay). Your needle crits restore 1.5% max linh lực (once per 1 s).

## Capstones

| Capstone | Kind | Rule | Closes | Near |
|---|---|---|---|---|
| **Ten Thousand Needles Return (Vạn Châm Quy Tông)** | keystone | Each hit against a target with Sealed Meridian deals +20% more damage and extends Sealed Meridian by 1 pulse (once per 3 s) | Cannot use slow heavy arts (art speed cannot drop below +0%) | Điểm Huyệt |
| **One Needle Breaks Ten Thousand Wards (Nhất Châm Phá Vạn Pháp)** | keystone | Your hits ignore block and gain +35% ward bypass | You deal 15% less direct damage to unshielded foes | Xuyên Giáp |
| **Heavenly Thread Without Shadow (Thiên Tơ Vô Ảnh)** | keystone | Your basic hits have a 25% chance to trigger an extra micro-hit (`c_trig` 0.30, once per 0.6 s) | Your max health is reduced by 12% | Dẫn Tuyến |

## Rivalries & Synergies

- **Rival:** `luy` (*Ten-Thousand-Fold Sky Rampart*) vs `cham_needle` (*One Needle Breaks Ten Thousand Wards*) — absolute bastion vs absolute ward-piercing needle.
- **Synergies:** Pairs naturally with crit-linh lực or status-stacking builds that benefit from rapid hit counts.

## World Trial

- **`ev_dao_trial_cham_needle`** (`on_discover` at `ruin`, `herb_valley`, `sect`): A bronze acupoint figure beside a case of spider-fine silver needles. Offers Glimpse (`cham_needle`), Resonance (+1 tree point), Dao Slip (`cham_needle`), or a quiet departure.
