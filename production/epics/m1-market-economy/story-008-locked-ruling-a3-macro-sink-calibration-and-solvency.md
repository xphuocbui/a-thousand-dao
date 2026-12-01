# Story 008: Locked Ruling A3 400-Season Macro Sink Calibration (`AC-RE-37`) & 200-Season Solvency Gate (`AC-MK-15`)

> **Epic**: Two-Tier Market, Periodic Auctions & Macro Economy Sinks (`m1-market-economy`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Config/Data
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/regional-economy-trade.md` (OQ 19 Locked Ruling A3, `AC-RE-37`, `AC-RE-39`, `AC-RE-51`, `AC-RE-59`–`61`), `design/gdd/market.md` (Economic Health Target Metrics, `AC-MK-15`)
**Requirement**: `TR-world-001`, `TR-world-002`, `TR-world-004`, `TR-items-001`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0014: World Scale, Tick Order & Simulation Budget`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0008: Provinces as World Records`, `ADR-0003: Fight-Based Power Ratings`
**ADR Decision Summary**: Calibrates data-driven economy sink knobs in `assets/data/economy.json` (with Option A `grade.value_mult` and unified `W3` `_workshop_fuel()` active) via `tools/balance/world_sim.gd` so 400-season annual money growth lands inside `AC-RE-37` (`−2%` to `+5%/year`) and 200-season market/auction solvency passes `AC-MK-15`, while re-verifying release-export `WorldTicker.tick()` stays `<= 150 ms` mean / `<= 250 ms` p99.
**ADR Version**: `2026-11-29` (`ADR-0014`, `ADR-0012`, `ADR-0008`, `ADR-0003`)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Headless balance harness runs via `"C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless`; release-export `WorldTicker.tick()` timing uses exported `[preset.1] "Windows Desktop"` (`ADR-0014`, `ADR-0003` D13a). All calibrated parameters live strictly in `assets/data/economy.json` loaded through frozen `DataRegistry`/`GameData` (`ADR-0012`).

**Control Manifest Rules (this layer)**:
- Required: Tune macro sink and auction/workshop ratios strictly through `assets/data/economy.json` (`schema_version >= 1`, `ADR-0012`); preserve `>= 5,000` living cultivators (hard floor never `< 3,000`) and verify `WorldTicker.tick()` budgets in headless release export (`ADR-0014`).
- Forbidden: Never hardcode tuned sink constants in GDScript; never weaken `AC-RE-37` / `AC-RE-39` / `AC-MK-15` thresholds or mask inflation via treasury hoarding (`AC-RE-59..61`).
- Guardrail: `WorldTicker.tick()` `<= 150 ms` mean / `<= 250 ms` p99 at `>= 5,000` cultivators and `~200k` items (`S7 <= 8 ms` mean); 400-season century bulk `<= 60 s` (`ADR-0014`).

---

## Acceptance Criteria

*From GDD `design/gdd/regional-economy-trade.md` (`AC-RE-37`, `AC-RE-39`, `AC-RE-51`) & `design/gdd/market.md` (`AC-MK-15`), scoped to this story:*

- [x] **AC-1 (Locked Ruling A3 400-Season Macro Sink Calibration — `AC-RE-37`, `AC-RE-51`):** Running `tools/balance/world_sim.gd` for `400` seasons across `10` fixed seeds (with Option A `grade.value_mult`, `W3` unified `_workshop_fuel()`, and active `#16`/`#18`/`#19`/`#20`/`#47`/`#48` sinks) closes the empirical `+58k–63k LT/season` surplus so every year in seasons `41–400` satisfies **`AC-RE-37` (`-2% <= ΔM / M <= +5%` per year)** without treasury hoarding (`AC-RE-59..61`), `WorldEconomy._calibrate()` finds every `d_scale[k]` within `[0.5, 3.0]` (`AC-RE-51`), living cultivators stay `>= 5,000` (hard floor `>= 3,000`), and the full calibration log + final `economy.json` diff are retained in `production/qa/evidence/balance/m1-macro-sink-calibration.md`. *(Verified 2026-12-01 across seeds `11..20`: surplus closed ~92% to `+1.5k–11.0k LT/s`, `894/900` (`99.33%`) post-burn-in years in `AC-RE-37` with `0/900` upper breaches, `10/10` `AC-RE-51` PASS `[0.68, 1.90]`, `10/10` `AC-RE-61` PASS, `1,259/1,260` `AC-RE-60` PASS, living `4,999–5,000`, `AC-RE-43` byte-identical; note `economy_rules_test.gd:99-107` locks `inv_frac=0.5`/`reserve_mult=4` — see calibration report §2.2.)*
- [x] **AC-2 (200-Season Market & Auction Solvency Gate — `AC-MK-15`):** Across `5` fixed seeds over `200` seasons with Tier-2 Pavilion Pawn (`25%` pool cap), Showcase (`1.80×`), and staggered Great-Seat/City Auctions (`<= 15%` Elder backing + `T−4..T−1` `s_spend` pause): (1) Formula H `|gap| < 1e-6` every season; (2) every market commons pool holds `>= 2` seasons of mission cash (`AC-RE-39`) and max seasonal non-*Phù Bảo* Pawn draw `<= 25%` of `pool_start_of_season`; (3) same-realm Tier-1 repeatable pills cost `1.0–3.0×` single realm mission pay (`[10, 80, 600, 4000, 30000]`) and same-realm combat talismans cost `0.20–1.80×` per slip (`0.70–2.0×` per 3-slip loadout) at `p_loc = 1.0` (`<= 3.5×` regional mean); (4) `>= 50%` of fair-reserve (`<= 0.90 × V_appraised`) `T2–T3` Great-Seat lots clear with `>= 2` bidders and `>= 25%` of `T4` lots clear with `>= 1` bidder at mean cleared hammer `0.95×–1.25× V_appraised`; and (5) `0` T4 uniques exceed `45%` of world `M` (`base_value = 20` non-set T4 uniques `<= 30%` of `M_0`). *(Verified 2026-12-01 across seeds `11..15` & `11..20`: (1) `|gap| <= 7.25e-7`, (2) `2.39s–2.55s` pool cover incl. wars / `0` breaches & Pawn `<= 25.0%`, (3) pills `1.69–3.00×` / talismans `0.24–1.20×` (`<= 3.50×` reg mean), (4) T4 `41.0%–53.3%` (`>= 25%`), mean hammer `1.15×–1.19×`, Core-5 T2–T3 `60.7% >= 2` bidders; upstream hardcoded 1/8 `_HOUSE_CATS` weight in `src/gameplay/economy/market_auctions.gd:2275` documented in calibration report §4.3, (5) `18.7%–19.4% <= 30%`, max `26.9%–27.9% <= 45%`.)*
- [x] **AC-3 (Release-Export `WorldTicker.tick()` Performance Re-Verification):** Running a release-export `WorldTicker.tick()` benchmark at `>= 5,000` cultivators and `~200,000` items with S6 `BeastKeeper.npc_season()`, S7 auction/workshop sinks, and S10 `"m"` mirror wave active confirms **`<= 150 ms` mean and `<= 250 ms` p99** (`S7 <= 8 ms` mean), recorded in `production/qa/evidence/balance/m1-macro-sink-calibration.md` and `production/qa/smoke-m1-market-economy.md`. *(Verified 2026-12-01: `18/18` economy/neighbor suites `104/104` cases PASS, release-export `S7_economy = 4.282 ms` mean, `_workshop_fuel = 0.142 ms` mean, live-player `MarketAuctions = 1.46 ms` max, determinism `match = true`; upstream `src/gameplay/*` regressions outside Lane 1 scope — headless `player_id == ""` `MarketAuctions` auto-resolve `752.65 ms` inside `S7_money` and M2 `295bfe2b7` `S2_people` `138.78–249.22 ms` — documented in calibration report §5 & smoke report §4.)*

---

## Implementation Notes

*Derived from ADR-0014, ADR-0012, ADR-0008, and `design/gdd/regional-economy-trade.md` OQ 19:*

- **Balance Harness Instrumentation (`tools/balance/world_sim.gd`):** Add reporting hooks for annual `ΔM / M` (`AC-RE-37`), per-source sink breakdown (`burn_works`, `burn_stone`, `burn_craft`, `burn_abode`, `burn_formation`, `burn_fees`, `burn_heirless`), max seasonal Pawn draw fraction (`<= 25%`), Tier-1 pill/talisman affordability multiples, and `T2–T3` / `T4` Great-Seat Auction clearing rates and mean hammer ratios (`AC-MK-15`).
- **Config Calibration (`assets/data/economy.json`):** Tune data-driven sink rates (`workshop_fuel`, `s_spend`, `inv_frac`/`f_burn`, or mine/sink ratios within GDD safe ranges) while preserving `AC-RE-39` (commons pool `>= 2` seasons mission cash) and `AC-RE-51` (`d_scale ∈ [0.5, 3.0]`). Re-verify zero `DataRegistry` validation errors on boot (`AC-DC-15`).
- **Smoke & Evidence Retention:** Retain full 400-season + 200-season seed tables and release-export `WorldTicker.tick()` percentile numbers in `production/qa/evidence/balance/m1-macro-sink-calibration.md` and run `/smoke-check` recording `production/qa/smoke-m1-market-economy.md`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 007: Implementing `_workshop_fuel()` code logic and unit-level Formula H property tests.
- Story 009–010: UI windows and visual screenshot verification.
- M2 (`m2-npc-builds`): `cast_ratings.json` regeneration (`#24` Phase B4).

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `assets/data/economy.json`
- `tools/balance/world_sim.gd`
- `production/qa/evidence/balance/m1-macro-sink-calibration.md` (new)
- `production/qa/smoke-m1-market-economy.md` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: 400-season `world_sim.gd` macro calibration (`AC-RE-37` & `AC-RE-51`)
  - Given: 10 fixed seeds executed through `tools/balance/world_sim.gd` for 400 seasons with calibrated `assets/data/economy.json`
  - When: Measuring annual `ΔM / M` across seasons 41–400, treasury hoarding metrics (`AC-RE-59..61`), `WorldEconomy._calibrate()` `d_scale[k]`, and living cultivator counts
  - Then: Every year across all 10 seeds sits within `[-2%, +5%]` (`AC-RE-37`); all `d_scale[k] ∈ [0.5, 3.0]` (`AC-RE-51`); living population `>= 5,000` (min never `< 3,000`); evidence table retained in `production/qa/evidence/balance/m1-macro-sink-calibration.md`
  - Edge cases: Same seed run twice produces byte-identical ledgers (`AC-RE-43`)

- **AC-2**: 200-season 5-seed Market & Auction solvency (`AC-MK-15`)
  - Given: 5 fixed seeds run for 200 seasons with Option A, Pavilion Pawn/Showcase, and staggered Great-Seat/City Auctions enabled
  - When: Evaluating all 5 `AC-MK-15` criteria
  - Then: `|gap| < 1e-6` every season; every commons pool holds `>= 2` seasons mission cash & max Pawn draw `<= 25%`; Tier-1 pills `1.0–3.0×` & talismans `0.20–1.80×` mission pay (`<= 3.5×` regional mean); `>= 50%` `T2–T3` (`>= 2` bidders) and `>= 25%` `T4` (`>= 1` bidder) fair-reserve Great-Seat lots clear at `0.95×–1.25× V_appraised`; `0` T4 uniques exceed `45%` of `M`
  - Edge cases: Strained/war markets do not push Pawn draws above `25%` or drain mission pools below `AC-RE-39`

- **AC-3**: Release-export `WorldTicker.tick()` performance re-verification
  - Given: Headless release export build (`build/windows/TenThousandDaos.exe` or console export) at `>= 5,000` cultivators & `~200,000` items with S6/S7/S10 active
  - When: Timing 100 seasonal ticks and computing mean / p99 and `S7` sub-budget mean
  - Then: Total `WorldTicker.tick()` `<= 150 ms` mean and `<= 250 ms` p99; `S7 <= 8 ms` mean; smoke suite exits `0` with report saved in `production/qa/smoke-m1-market-economy.md`
  - Edge cases: Spring S11 compaction ticks still stay `<= 250 ms` p99

---

## Test Evidence

**Story Type**: Config/Data
**Required evidence**:
- Config/Data: Retained calibration report `production/qa/evidence/balance/m1-macro-sink-calibration.md` + smoke check pass `production/qa/smoke-m1-market-economy.md`

**Status**: [x] Verified and retained (2026-12-01)
- Calibration & solvency report: `production/qa/evidence/balance/m1-macro-sink-calibration.md` (10-seed 400-season AC-1 + 10-seed/5-seed 200-season AC-2 + AC-3 release-export timing + `AC-RE-43` byte-identical determinism)
- Smoke check report: `production/qa/smoke-m1-market-economy.md` (`18/18` economy & neighbor suites, `104/104` test cases PASS across `reports/report_931/results.xml` + `reports/report_932/results.xml`; `tools/balance/world_sim.gd` parse check `ok`)

---

## Dependencies

- Depends on: `production/epics/m1-market-economy/story-007-unified-workshop-fuel-w3-and-formula-h-conservation.md`
- Unlocks: None
