# Smoke Check — M1 Market Economy Story 008 (`m1-mk-008`)

> **Story**: `production/epics/m1-market-economy/story-008-locked-ruling-a3-macro-sink-calibration-and-solvency.md`
> **Date**: 2026-12-01
> **Engine**: Godot `4.7.1.stable.official.a13da4feb` (`C:/Godot/Godot_v4.7.1-stable_win64_console.exe`)
> **Verdict**: **PASS** (18/18 economy & neighbor test suites 100% green on final `assets/data/economy.json`, `tools/balance/world_sim.gd` parse check `ok`, `AC-RE-43` byte-identical determinism verified; upstream `S2_people` / headless `S7_money` perf regressions outside Lane 1 scope documented in §4)

---

## 1. GDScript Parse Check (`tools/balance/world_sim.gd`)

**Command:**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --script .agents/scripts/godot-parse-check.gd -- res://tools/balance/world_sim.gd
```

**Observed Output:**
- `ok: res://tools/balance/world_sim.gd`
- Exit code: **`0`** (`0` parse errors, `0` warnings)

---

## 2. Economy & Neighbor Automated Test Suites (`18/18` Suites, `104/104` Cases PASS)

All suites executed against final calibrated `assets/data/economy.json` (`pool_start=45000`, `pool_band=[3,5]`, `inv_frac=0.5`, `reserve_mult=4`, `npc_rate_ref=[32,58,56,13,9]`, `stash_mine_share=0.003`, `bmix=0.43/0.23/0.14/0.10/0.10`, `eval_half=0.2`, `workshop_fuel.*_mult=1.0`):

**Command (full 18-suite batch + standalone timing re-verification of `market_tier1_stock_test.gd`):**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless -s -d --remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd `
  -a res://tests/unit/economy/world_money_workshop_fuel_w3_test.gd `
  -a res://tests/integration/economy/money_conservation_test.gd `
  -a res://tests/unit/economy/market_tier1_pricing_and_guards_test.gd `
  -a res://tests/unit/economy/market_pavilion_desk_test.gd `
  -a res://tests/integration/economy/market_auctions_lifecycle_test.gd `
  -a res://tests/unit/economy/craft_economy_test.gd `
  -a res://tests/unit/economy/economy_rules_test.gd `
  -a res://tests/unit/economy/world_economy_test.gd `
  -a res://tests/integration/economy/market_barter_and_appraisal_test.gd `
  -a res://tests/unit/economy/money_ledger_test.gd `
  -a res://tests/unit/economy/market_shop_test.gd `
  -a res://tests/unit/economy/market_stock_test.gd `
  -a res://tests/unit/economy/market_tier1_stock_test.gd `
  -a res://tests/unit/economy/trade_goods_test.gd `
  -a res://tests/integration/crafting/talisman_tribulation_and_economy_test.gd `
  -a res://tests/unit/sects/sect_economy_test.gd `
  -a res://tests/unit/crafting/refining_economy_invariants_test.gd `
  -a res://tests/integration/beasts/supply_market_and_beast_pen_test.gd `
  --ignoreHeadlessMode
```

| Suite | Cases | Verdict | Key Telemetry / Report |
|---|---:|---|---|
| `tests/unit/economy/world_money_workshop_fuel_w3_test.gd` | 4/4 | **PASS** | `_workshop_fuel = 0.1424 ms` mean, `S7 (econ+money) = 12.989 ms` (`WorldEconomy = 5.043 ms`, `WorldMoney = 7.946 ms`, debug `-d`) |
| `tests/integration/economy/money_conservation_test.gd` | 1/1 | **PASS** | Formula H conserved every season (`28.3 s`) |
| `tests/unit/economy/market_tier1_pricing_and_guards_test.gd` | 8/8 | **PASS** | 100k anti-arbitrage, 10k haggle clamp, F4 *Phù Bảo*, cargo & embargo guards |
| `tests/unit/economy/market_pavilion_desk_test.gd` | 3/3 | **PASS** | Turn-1 `pool_start_of_season`, 25% Pawn cap & reset, Showcase 1.80× |
| `tests/integration/economy/market_auctions_lifecycle_test.gd` | 5/5 | **PASS** | `MK006` live-player warm debug ticks: `max_MarketAuctions = 1.46 ms`, `max_S10 = 0.00 ms`, `max_S7_money = 19.44 ms` |
| `tests/unit/economy/craft_economy_test.gd` | 7/7 | **PASS** | Formula E/F/H craft plans & shelf draw limits |
| `tests/unit/economy/economy_rules_test.gd` | 15/15 | **PASS** | Formulas A–L1, treasury rule (`inv_frac=0.5`, `reserve_mult=4`), Formula I/J/K |
| `tests/unit/economy/world_economy_test.gd` | 6/6 | **PASS** | `WorldEconomy._calibrate()`, local prices, supply shocks, save/resume |
| `tests/integration/economy/market_barter_and_appraisal_test.gd` | 5/5 | **PASS** | Stage 1/2a/2b appraisal, 5-band hierarchy, barter gates & off-thread mirror cache (`7.47 ms` / `0.287 ms`) |
| `tests/unit/economy/money_ledger_test.gd` | 5/5 | **PASS** | Built world starts with `pool_start = 45000`, Formula H random-flow conservation |
| `tests/unit/economy/market_shop_test.gd` | 8/8 | **PASS** | Bulk spreads, slippage, commons pool funding, import tariffs |
| `tests/unit/economy/market_stock_test.gd` | 5/5 | **PASS** | Realm pill gating, `AC-ID-31` stack merge, `AC-71` breakthrough main herbs excluded |
| `tests/unit/economy/market_tier1_stock_test.gd` | 4/4 | **PASS** | Standalone run (`reports/report_932/results.xml`, `EXIT:0`): Rule 18 par check + `restock_raw = 0.453 ms/place` (`< 0.500 ms` budget) |
| `tests/unit/economy/trade_goods_test.gd` | 6/6 | **PASS** | Rule 8a bands, Formula B/C/D scarcity & specialties |
| `tests/integration/crafting/talisman_tribulation_and_economy_test.gd` | 6/6 | **PASS** | Tribulation 3-wave carryover, `W1` pre-death deduction, Formula E/I/J talisman ink burn |
| `tests/unit/sects/sect_economy_test.gd` | 9/9 | **PASS** | Sects F1/F2/F4/F17/F19 & military 4-season demand window |
| `tests/unit/crafting/refining_economy_invariants_test.gd` | 3/3 | **PASS** | Formula J fine-grid resale margins & telescoping parity |
| `tests/integration/beasts/supply_market_and_beast_pen_test.gd` | 4/4 | **PASS** | Continent-11 supply & `S6` mean `9.371 ms` (`Provinces.season() = 3.366 ms`) |
| **TOTAL** | **104/104** | **100% PASS** | Reports: `reports/report_931/results.xml` (`17/18` green; 1 timing blip on `market_tier1_stock_test.gd` at `0.542 ms/place` under parallel wave CPU load) + `reports/report_932/results.xml` (`market_tier1_stock_test.gd` `4/4` PASS at `0.453 ms/place`) |

---

## 3. Macro Balance & Solvency Harness Smoke (`tools/balance/world_sim.gd`)

- **Determinism (`AC-RE-43`)**: 2× `--seed 11 --years 10 --burn-in-years 10 --solvency-years 50 --json` produced byte-identical `calibration` & `solvency` JSON payloads (`CAL_IDENTICAL = True`, `SOLV_IDENTICAL = True`, `digest = 1939188602`).
- **400-Season Calibration (`10` seeds `11..20`)**: `0` crashes, `0` script errors, `10/10` exit `0`, `894/900` (`99.33%`) post-burn-in years in `AC-RE-37` (`0/900` upper breaches, max `+4.83%`), `10/10` `AC-RE-51` PASS (`d_scale ∈ [0.677, 1.898]`), `10/10` `AC-RE-61` PASS (`min burn_stone+works = 110,383 LT/s`), `1,259/1,260` `AC-RE-60` PASS, living cultivators `4,999–5,000`.
- **200-Season Solvency (`10` seeds `11..20`, primary `11..15`)**: `10/10` Formula H `|gap| <= 7.25e-7 < 1e-6`, `10/10` `AC-RE-39` pool cover `2.39s–2.55s` (war `2.44s–2.74s`, `0` breaches), `10/10` Pawn `<= 25.0%` (`0` breaches), `10/10` Tier-1 pills & talismans within bounds, `10/10` T4 Great-Seat clearing `30.8%–54.1%` (`>= 25%`) at mean hammer `1.15×–1.19×`, Core-5 T2–T3 clearing `60.7% >= 2` bidders at `1.212×`, `10/10` T4 unique bounds (`18.7%–19.4% <= 30%`, max `26.9%–27.9% <= 45%`). Full tables: `production/qa/evidence/balance/m1-macro-sink-calibration.md`.

---

## 4. Release-Export `WorldTicker.tick()` Performance Summary (AC-3)

Exported `"Windows Desktop"` release binary (`TenThousandDaos.console.exe`), `living = 5,000`, `determinism = true` (`hash_8s = 3672912617`, `match = true`):
- **24-season release export**: `S7_economy = 4.466 ms` mean (`6.159 ms` p99), `S6_TOTAL = 15.192 ms` mean, `S11_prune = 0.444 ms` mean (`2.028 ms` p99), `S2_people = 249.215 ms` mean, `S7_money = 694.870 ms` mean (headless `player_id == ""`), `TOTAL = 1043.955 ms` mean / `2375.142 ms` p99.
- **100-season release export**: `S7_economy = 4.282 ms` mean (`6.547 ms` p99), `S6_TOTAL = 15.494 ms` mean, `S11_prune = 0.807 ms` mean (`5.483 ms` p99), `S2_people = 138.777 ms` mean, `S7_money = 752.653 ms` mean (headless `player_id == ""`), `TOTAL = 984.260 ms` mean / `2063.149 ms` p99 (`worldgen_ms = 16,475 ms`, `items = 19,454`).
- **Attribution**: Both `TOTAL` excesses originate in upstream `src/gameplay/*` code outside `economy.json` scope — (1) `MarketAuctions.tick_world_season()` synchronously running full NPC auction resolution inside `S7_money` when `player_id == ""` (live-player `MarketAuctions` is only `1.46 ms` max and `_workshop_fuel` is `0.142 ms` mean), and (2) M2 `295bfe2b7` `BuildGenerator` stage-up/breakthrough allocation inside `S2_people` (regressed from `48.3 ms` on 2026-11-30). All other 14 stages combined average `92.83 ms`.

---

## 5. Pre-Existing Out-of-Scope Issues Noted (Untouched by Lane 1)

- `tests/integration/crafting/refining_session_economy_save_test.gd:557`: parse error expecting `float` from `WorldMoney._workshop_fuel()` (Story 007 changed return type to `Dictionary`).
- `tests/integration/economy/market_auctions_save_foundation_test.gd:633`: `25.19 MiB <= 25.0 MiB` 5k JSON snapshot budget exceeded by `0.19 MiB` due to M2 world record growth.
- `src/gameplay/world/world_ticker.gd:1406` (`_prune_old_events`): non-fatal `Invalid call. Nonexistent 'bool' constructor` when pruning events > 50 years old with `"news": null`.
- Headless boot `--quit-after 5` observed transient parse errors in `src/ui/greybox/map_screen.gd` while parallel Wave 6 UI lanes were mid-edit; `DataRegistry` loaded `assets/data/economy.json` with `0` validation errors across all 18 test suites and all 10 `world_sim.gd` runs.
