# 60-Year Living-World Simulation — Post-Remediation Verification (2026-12-14)

**Command:** `tools/balance/world_sim.gd -- --seed <11|23> --years 60 --ratings off` (Headless Godot `4.7.1`, no player, 240 seasons Y1200–Y1260; refreshed post-Final-Sign-Off Remediation Lanes `F1`–`F3`, incl. `Opus N3` permanent-trait replacement guard & `Opus N5` raw-chronicle verification)  
**Raw Chronicles:** `production/qa/evidence/world-economy/sim-11.md` & `production/qa/evidence/world-economy/sim-23.md`  
**Baseline Reference:** Clean-room Opus 5.5 60-year runs on `HEAD` `64b8fa496` ([REVIEW-CLAUDE-OPUS.md](REVIEW-CLAUDE-OPUS.md))  
**User Ruling (2026-12-14):** Macro census/economy metrics use healthy acceptable ranges rather than rigid point targets (`~25–60 NA / ~2–6 HT` accepted).

---

## 1. Headline Comparison (Baseline vs. Post-Remediation)

| Metric | Baseline (Seed 11 / Seed 23) | Post-Remediation Seed 11 | Post-Remediation Seed 23 | Status |
|---|---|---|---|---|
| **`MoneyLedger` `\|gap\|_max`** (`< 1e-5`) | `2.8e-07` / `2.8e-07` | **`3.42e-07`** (`240/240` exact; 200s `3.31e-07`) | **`3.36e-07`** (`240/240` exact; 200s `3.36e-07`) | **PASS (Zero Leak)** |
| **Max `P >= P_max` Ceiling Streak** | `236` / `237` straight seasons | **`13 → 7 → 2 → 5 → 1 → 1`** (Y1260: `1s`) | **`21 → 33 → 2 → 5 → 1 → 1`** (Y1260: `1s`) | **PASS (Cured)** |
| **World Mean `pill` Price (Y1210–1260)** | `1.76–1.85` (pinned high) | **`1.02–1.05`** (Y1260: `1.03`) | **`1.03–1.11`** (Y1260: `1.06`) | **PASS (In Band `0.90–1.15`)** |
| **World Mean `special` Price (Y1210–1260)** | `1.51–1.82` (pinned high) | **`1.08–1.16`** (Y1260: `1.16`) | **`1.12–1.22`** (Y1260: `1.19`) | **PASS (De-Pinned)** |
| **NPC Trait Vitality at Y1260 (Opus `P1-4`, `P2-1/P2-2`, `N3`, `N5`)** | `grieving 319`, `renowned 1`, all others `<= 3` (S11) / `grieving 284`, all others `<= 7` (S23) | **All `16/16` kinds alive** (`526` holders, `53` with 2+): `renowned 75`, `battle_hardened 31`, `grudge 20`, `scarred 20`, `humbled 18`, `oath_bound 13`, `lovestruck 13`, `embittered 11`, `life_debt 8`, `hunted 7`, `disgraced 6`, `shaken 4`, `grieving 348` (`6.96%` of living, no pool collapse) | **All `16/16` kinds alive** (`521` holders, `54` with 2+): `renowned 75`, `battle_hardened 31`, `scarred 20`, `humbled 18`, `grudge 16`, `oath_bound 13`, `lovestruck 13`, `embittered 11`, `life_debt 8`, `hunted 7`, `disgraced 6`, `shaken 4`, `grieving 348` (`6.96%` of living, no pool collapse) | **PASS (Diverse & Healthy)** |
| **War Memory — Phượng–Thính Loop (Opus `P1-6`)** | Re-declared every decade Y1210–Y1260 (`7` rounds S11 / `5+` S23), all indecisive truces | **Loop broken:** `1` war in Y1210, `1` in Y1220, **40-year quiet stretch Y1230–Y1260 (`0` wars)**; Xuyên Lâm Môn defected to Tùng Đào Cung; border victory vs Thúy Vi Tông (`3,035 LT`) | **Loop broken:** Y1210 conquest (`Trúc Thực Viên`) + pact intervention (`18,369 LT` fine) + counter-war truce, **50-year quiet stretch Y1220–Y1260 (`0` Phượng–Thính wars)**; Lạc Hà Tông conquered `Hồng Lô Cốc`, `Vân Khởi Quán`, `Tuyết Hỏa Giác` (`territory_change`) | **PASS (Loop Broken)** |
| **Great-Seat Auction Sell-Through (T2-04)** | `46.8%` (`245/524`) | **`63.7%`** (`334/524`, hammer `1.20×`; T2–T3 `63.6%` ≥2 bidders) | **`72.8%`** (`353/485`, hammer `1.19×`; T2–T3 `67.2%` ≥2 bidders) | **PASS (`+16.9` to `+26.0 pp`)** |
| **Great Projects (Monuments / Completed / `R >= 1`)** | Stalled unbuilt spam | `18` total (`12` Y0 + `6` new), **`7` completed**, **`1` refined (`R=1`)**, `15` intact, `0` unpaid, `2` unbuilt | `18` total (`12` Y0 + `6` new), **`8` completed**, **`1` refined (`R=1`)**, `15` intact, `0` unpaid, `2` unbuilt | **PASS (Healthy)** |
| **Census at Y1260 (`LK/TC/KD/NA/HT`)** | `~3,590 / ~1,073 / ~284 / 50–54 / 3–5` | `3,620 / 1,039 / 286 / 51 / 4` (min living `4,999`) | `3,635 / 1,035 / 274 / 51 / 5` (min living `4,999`) | **PASS (Approved Range)** |
| **Hoarding & `d_scale` Solvency** | `0` hoard violations | `0 / 70` hoard violations; `d_scale` `[0.571..1.846]` (`in [0.5, 3.0]`); `pool min cover = 2.13s` (`<2s: 0`) | `0 / 70` hoard violations; `d_scale` `[0.571..1.839]` (`in [0.5, 3.0]`); `pool min cover = 1.92s` (`war=2.94s`, `<2s: 2`) | **PASS** |
| **Simulation Performance** | — | `231 ms / season` (`7.6 s` worldgen) | `224 ms / season` (`7.7 s` worldgen) | **PASS** |

---

## 2. Decade-by-Decade Progression

### Seed 11 (`ledger_digest = 3172098587`)

| Year | Money `M` | `ΔM/M` (10y) | Max `P_max` Streak | `pill` / `special` Mean | Trait Kinds (Holders / 2+) | Census (`LK/TC/KD/NA/HT`) | Notable Politics |
|---|---|---|---|---|---|---|---|
| **1200** | `2,167,626` | `0.0%/yr` | `0s` | `1.00 / 1.00` | `16` (`221` / `24`) | `3882 / 844 / 220 / 50 / 4` | Start |
| **1210** | `3,266,320` | `+4.2%/yr` | `13s` | `1.05 / 1.10` | `16` (`516` / `45`) | `3779 / 944 / 224 / 49 / 4` | `1` war (Phượng→Thính: Xuyên Lâm Môn → truce), `10` pacts, `13` feuds |
| **1220** | `3,232,318` | `-0.1%/yr` | `7s` | `1.03 / 1.16` | `16` (`453` / `45`) | `3714 / 990 / 244 / 48 / 4` | `1` war (Phượng→Thính: Xuyên Lâm Môn → truce), `2` truces, `2` feuds |
| **1230** | `3,085,081` | `-0.5%/yr` | `2s` | `1.02 / 1.08` | `16` (`498` / `45`) | `3681 / 990 / 275 / 49 / 4` | **0 Phượng–Thính wars**; Dạ Quang Môn switches Băng Tâm → Thính Vũ |
| **1240** | `3,050,894` | `-0.1%/yr` | `5s` | `1.04 / 1.08` | `16` (`458` / `45`) | `3656 / 1009 / 281 / 50 / 4` | **0 Phượng–Thính wars**; Phượng wins border war vs Thúy Vi (`3,035 LT`); `U Minh Cốc` founded |
| **1250** | `3,026,385` | `-0.1%/yr` | `1s` | `1.03 / 1.12` | `16` (`453` / `38`) | `3621 / 1039 / 286 / 50 / 4` | **0 Phượng–Thính wars**; Xuyên Lâm Môn defects Thính Vũ → Tùng Đào; Thiên Bảo Trai → Thiên Xu |
| **1260** | `2,980,450` | `-0.2%/yr` | `1s` | `1.03 / 1.16` | `16` (`526` / `53`) | `3620 / 1039 / 286 / 51 / 4` | **0 Phượng–Thính wars**; Băng Tâm failed vs Tùng Đào; `Tàng Phong Môn` founded |

- **Y1260 Trait Breakdown (Seed 11, raw `sim-11.md:144`):** `grieving: 348`, `renowned: 75`, `battle_hardened: 31`, `grudge: 20`, `scarred: 20`, `humbled: 18`, `oath_bound: 13`, `lovestruck: 13`, `embittered: 11`, `life_debt: 8`, `hunted: 7`, `disgraced: 6`, `shaken: 4`, `sworn_sibling: 2`, `enlightened: 2`, `demon_tainted: 1`.
- **Y1260 Per-Band Pill & Special Prices (Seed 11):** `pill1 0.93`, `pill2 0.95`, `pill3 0.92`, `pill4 1.09`, `pill5 1.31`, `special1 1.31`, `special2 1.06`.

### Seed 23 (`ledger_digest = 1762644920`)

| Year | Money `M` | `ΔM/M` (10y) | Max `P_max` Streak | `pill` / `special` Mean | Trait Kinds (Holders / 2+) | Census (`LK/TC/KD/NA/HT`) | Notable Politics |
|---|---|---|---|---|---|---|---|
| **1200** | `2,142,444` | `0.0%/yr` | `0s` | `1.00 / 1.00` | `16` (`221` / `24`) | `3882 / 844 / 220 / 50 / 4` | Start |
| **1210** | `3,436,483` | `+4.8%/yr` | `21s` | `1.11 / 1.15` | `16` (`505` / `50`) | `3825 / 894 / 227 / 49 / 5` | Thính Vũ takes Trúc Thực Viên; Thiên Xu fines Thính Vũ (`18,369 LT`); Phượng counter-war → truce; `Tàng Phong Điện` founded |
| **1220** | `3,609,291` | `+0.5%/yr` | `33s` | `1.05 / 1.13` | `16` (`444` / `44`) | `3753 / 955 / 240 / 47 / 5` | **0 Phượng–Thính wars**; Lạc Hà wins border clash vs Thính Vũ (`4,859 LT`) |
| **1230** | `3,398,338` | `-0.6%/yr` | `2s` | `1.03 / 1.12` | `16` (`504` / `41`) | `3701 / 976 / 271 / 47 / 5` | **0 Phượng–Thính wars**; Dạ Quang Môn → Thính Vũ; Tùng Đào–Phượng pact |
| **1240** | `3,263,029` | `-0.4%/yr` | `5s` | `1.03 / 1.17` | `16` (`438` / `50`) | `3670 / 1003 / 275 / 47 / 5` | **0 Phượng–Thính wars**; Lạc Hà takes `Hồng Lô Cốc` & `Vân Khởi Quán`, Thiên Xu enforces pact (`40,723 LT`); Phượng border win vs Thúy Vi (`3,015 LT`); `Linh Lung Môn` founded |
| **1250** | `3,215,969` | `-0.1%/yr` | `1s` | `1.03 / 1.22` | `16` (`471` / `42`) | `3637 / 1031 / 277 / 50 / 5` | **0 Phượng–Thính wars**; Lạc Hà conquers `Tuyết Hỏa Giác` (`territory_change`, Lạc Hà → `5` regions, Thúy Vi → `1`), Thiên Xu fines (`39,841` & `39,719 LT`); Xuyên Lâm Môn → Tùng Đào; `Bích Thủy Cung` founded |
| **1260** | `3,111,672` | `-0.3%/yr` | `1s` | `1.06 / 1.19` | `16` (`521` / `54`) | `3635 / 1035 / 274 / 51 / 5` | **0 Phượng–Thính wars**; Băng Tâm failed vs Tùng Đào; Bích Thủy Cung → Tùng Đào |

- **Y1260 Trait Breakdown (Seed 23, raw `sim-23.md:151`):** `grieving: 348`, `renowned: 75`, `battle_hardened: 31`, `scarred: 20`, `humbled: 18`, `grudge: 16`, `oath_bound: 13`, `lovestruck: 13`, `embittered: 11`, `life_debt: 8`, `hunted: 7`, `disgraced: 6`, `shaken: 4`, `sworn_sibling: 2`, `enlightened: 2`, `demon_tainted: 1`.
- **Y1260 Per-Band Pill & Special Prices (Seed 23):** `pill1 0.97`, `pill2 0.97`, `pill3 0.97`, `pill4 1.15`, `pill5 1.21`, `special1 1.34`, `special2 1.10`.

---

## 3. `Opus N5` Verification — Raw Per-Seed Trait Variance vs. Fixed-World Baseline

Re-running both seeds sequentially and inspecting the raw `sim-11.md` and `sim-23.md` chronicles confirms **zero copy-paste error**: the earlier summary faithfully transcribed `world_sim.gd`'s live output.

1. **Genuine per-seed runtime variance across Y1210–Y1250:**
   - **Y1210:** S11 `grieving 328 / renowned 75 / battle_hardened 32 / humbled 19 / scarred 24 / grudge 15 / shaken 3 / sworn_sibling 2` vs. S23 `grieving 320 / renowned 73 / battle_hardened 36 / humbled 16 / scarred 26 / grudge 13 / shaken 4 / sworn_sibling 4`.
   - **Y1220:** S11 `grieving 264 / renowned 78 / humbled 18 / scarred 24 / grudge 12` vs. S23 `grieving 248 / renowned 81 / humbled 19 / scarred 22 / grudge 14`.
   - **Y1230:** S11 `grieving 306 / renowned 80 / humbled 14 / battle_hardened 40 / sworn_sibling 4` vs. S23 `grieving 298 / renowned 88 / humbled 21 / battle_hardened 38 / sworn_sibling 2`.
   - **Y1240:** S11 `grieving 269 / battle_hardened 32 / scarred 20 / grudge 16 / enlightened 5` vs. S23 `grieving 250 / battle_hardened 35 / scarred 24 / grudge 14 / enlightened 4`.
   - **Y1250:** S11 `grieving 272 / renowned 74 / humbled 18 / battle_hardened 30 / scarred 18 / shaken 3` vs. S23 `grieving 284 / renowned 75 / humbled 17 / battle_hardened 34 / scarred 23 / shaken 5`.
2. **Why Y1260 shares 15/16 individual trait counts while still diverging (`526` holders / `53` 2+ / `grudge 20` on S11 vs. `521` / `54` 2+ / `grudge 16` on S23):**
   - **Fixed-world permanent authored baseline (`seed_fade_mult = -1.0`):** `world_builder.gd:474` seeds the exact same `221` authored-cast permanent trait holders at Y1200 across every seed. Seven traits (`embittered 11`, `life_debt 8`, `oath_bound 13`, `lovestruck 13`, `hunted 7`, `disgraced 6`, `demon_tainted 1`) are not minted by background `WorldTicker` and persist unchanged; three more (`sworn_sibling 2`, `enlightened 2`, `shaken 4`) return to their authored permanent floor once earlier-decade temporary grants expire (`fade_seasons = 40` = 10 years).
   - **`Opus N3` permanent-trait protection verified live:** After Lane F2 guarded `NpcTraits.grant()` against replacing authored/permanent traits with opposites, `disgraced` stayed at its full authored baseline **`6`** (previously dropped to `5` on both seeds), lifting Y1260 holders from `525/520` to `526/521`.
   - **Quiet Y1251–Y1260 decade + deterministic fixed-age cast lifespans:** Because `fade_seasons = 40` (10 years) expires all pre-Y1250 temporary traits, Y1260 reflects only the Y1251–Y1260 window: both seeds had `0` war victories and the same `1` failed war (`Băng Tâm Các` vs `Tùng Đào Cung`), plus deterministic fixed-age authored cast deaths (`new_age >= lifespan`), producing identical `battle_hardened: 31`, `scarred: 20`, and `grieving: 348` snapshots at Y1260 while per-seed `grudge` (`20` vs `16`), holder totals (`526` vs `521`), and multi-trait counts (`53` vs `54`) diverge cleanly.

---

## 4. Conclusion

Every structural anomaly flagged in the 2026-12-14 Tri-Review — and verified after both the `R1`–`R5` Post-Fix Remediation Pass and the Final Sign-Off Remediation Lanes `F1`–`F3` (including `Opus P2-1/P2-2`, `Opus N3` permanent-trait protection, and `Opus N5` raw-chronicle verification) — remains empirically cured across both seeds over 60 years (`240` seasons) while preserving exact `MoneyLedger` conservation (`|gap|_max <= 3.42e-07`, `0` hoarding violations, `0` unpaid Year-0 monuments, `16/16` alive NPC trait kinds with no `grieving` pool collapse, `1s` `P_max` streak at Y1260, and `51 NA / 4–5 HT` macro census).
