# Epic: Two-Tier Market, Periodic Auctions & Macro Economy Sinks

> **Milestone**: M1 (Craft & Economy Redesigns + Locked Ruling A3 Sinks)
> **Layer**: Feature *(includes Foundation 21st `WorldDB` table `"auctions": "c"` & `SAVE_VERSION = 3` additive round-trip)*
> **GDD**: `design/gdd/market.md` (`#20`, Approved 2026-11-29), `design/gdd/regional-economy-trade.md` (`#43`, Approved 2026-11-23)
> **UX Spec**: `design/ux/market-window.md` (Approved 2026-11-30)
> **Architecture Module**: Market & Regional Economy (`src/core/world_db.gd` [`"auctions"`], `src/gameplay/economy/`, `src/gameplay/combat/ranking/` [`"m"` mirror wave], `src/ui/windows/market_window.*`, `barter_window.*`, `auction_house.*`)
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-11-29`)
> **Status**: In Progress
> **Stories**: 10 stories (2 Done, 8 Ready, 0 Blocked)

## Overview

Delivers the complete Two-Tier Market half-redesign (`#20`), the **21st `WorldDB` table (`"auctions": "c"`)**, and the **Locked Ruling A3 Macro Economy Sink Calibration (`#43` OQ 19)**. On **Tier 1 (Ordinary *Phường Thị* Stalls)**, hardens `restock_raw` (filtering `breakthrough_main_herbs` strictly before applying the `m.primary_market_place_id` hub-shelf visibility floor), implements settlement-tiered yearly common/consumable stocking with Rule 18 `shelf_protected` par manuals (`w_meta["par_manual_ids"]`), enforces Embargoed/Closed, Cargo Capacity, Raw Pre-Draw (`AC-TG-51b`), Look-only (`_guard_mutating()`), and Sect-Forbidden manual guards, and closes anti-arbitrage bounds on `buy_price_pct`/`sell_price_pct` and `#30` `haggle_prices` alongside the global `Plain / Graded` `100×` `spirit_stone_format` display setting.

On **Tier 2 (Non-Fungible & Unique Treasure Channels)**, adopts Option A's unified `#13` compressed `grade.value_mult = [1.0, 1.35, 1.9, 2.8, 4.0]` and the strictly monotone 5-band no-flip hierarchy (`0.55 < 1.15 < 1.215 < 1.25 < 1.80`) across: (1) **Treasure Pavilion Desk (*Vạn Bảo Lâu*)** instant pool-capped Pawn + arbitrage-proof Appraised Showcase with regional vault forwarding, (2) **Direct NPC Barter (*Dĩ Vật Dịch Vật*)** opening at `warm` (`att >= 10`) with off-main-thread mirror appraisal, and (3) **Staggered Periodic Great-Seat & Trade-City Auctions (*Đấu Giá Hội*)** with per-lot `reserved_listing_fee` escrow, season-`T` `"open"` transition, end-of-`T` `GameSession._pass_season` auto-resolve via `MoneyLedger.new(db, player)` strictly before `season += 1`/`ticker.tick()`, `T−4..T−1` Great-Seat `s_spend` saving pause, `T−2` `SeasonBatch` `"m"` mirror wave outside `budget`/`panel_budget`, `MarketAuctions.on_person_death` before `estate_at_death`, and non-deleting Place Claim Box (`"claim:<place_id>:<person_id>"`). Unifies `_workshop_fuel()` execution order (`W3`) inside `WorldMoney.season()` after `_baskets`, calibrates 400-season `tools/balance/world_sim.gd` sinks inside **`AC-RE-37` (`−2%` to `+5%/year`)** with Formula H `|gap| == 0`, and delivers the approved `MarketWindow`, `BarterWindow`, and `AuctionHouse` UI surfaces.

### Explicit Non-Goals / Phase D Deferrals
- **Unified `BuildGenerator.try_equip_acquired` NPC surplus-swap integration (`#24` Phase B3)** and **`cast_ratings.json` regeneration (`#24` Phase B4)** belong strictly to **M2** (`m2-npc-builds`).
- **`#35` Guidance Layer `T−4..T` Auction & Claim Box Advisor alerts** belong to **M2** (`m2-guidance-and-dao-do`).
- **Full `.po` / Tier-2 overlay localization** belongs to **M3** (`m3-localization`); **audio cues** belong to **M3** (`m3-audio-integration`).

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|------------------|-------------|
| `ADR-0002: Random Streams` | `ensure_stock` uses per-life keyed stream `RngUtils.stable_hash("mkt_stock:%d:%s:%d" % [game_seed, place_id, year])` (zero `session.rng` draws, never inside `GameQuery`); auction tie-breaks and appraisals stay deterministic. | LOW |
| `ADR-0003: Fight-Based Power Ratings` | Auction `T−2` mirror-duel Stage-2 evaluation runs via `SeasonBatch` worker `"m"` opcode (outside `budget`/`panel_budget`, both clones in `builds`/`profiles`) + pre-compiled `WorkerThreadPool` for late consignments without stalling main-thread frames. | MEDIUM |
| `ADR-0005: Tooltip Layer` | `MarketWindow`, `BarterWindow`, and `AuctionHouse` register all price, slippage, tariff, pool-liquidity, appraisal, and escrow `Breakdown` tooltips via `TooltipLayer.set_tip()` with `EscRouter` & AccessKit support. | HIGH |
| `ADR-0006: GameSession Facade & Frontend Rule` | All mutating Tier-1/Tier-2 trades, consignment, bidding, and Claim Box pickups execute off-thread via `GameSession` with `_guard_mutating()`; screens read strictly through pure-peek `GameQuery` copies. | MEDIUM |
| `ADR-0008: Provinces as World Records` | Preserves `Provinces.season` one-season lag before `WorldEconomy.season` / `WorldMoney.season` and reads settlement weights/hubs deterministically. | LOW |
| `ADR-0011: Save Format & WorldDB Persistence` | Adds the 21st `WorldDB` table (`"auctions": "c"`) under `SAVE_VERSION = 3` additive defaults, persisting `w_meta["par_manual_ids"]`, `reserved_listing_fee`, Place Claim Box records, and `shelf_protected` flags with deep-equal round-trips. | MEDIUM |
| `ADR-0012: Data-Driven Config & Worker Snapshot Contract` | Loads `economy.json`, compressed `#13` `grade.value_mult`, `session_actions.json`, and `ui_windows.json` `spirit_stone_format` strictly through frozen `DataRegistry`/`GameData`. | MEDIUM |
| `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract` | Reads `#40` `buy_price_pct`/`sell_price_pct` through ephemeral `StatSheet.build()` and exposes structured `Breakdown` steps for every price/appraisal readout. | LOW |
| `ADR-0014: World Scale, Tick Order & Simulation Budget` | Executes S0 end-of-`T` auction auto-resolve before `season += 1`, S7 `WorldEconomy` → `WorldMoney` (unified `_workshop_fuel()` after `_baskets`) → scheduled `"open"` transition, and S10 `"m"` mirror wave within `WorldTicker <= 150 ms` mean / `<= 250 ms` p99 (`S7 <= 8 ms` mean). | MEDIUM |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| `TR-sim-001` | Everything is deterministic from the seed: the same seed and actions give the same life | `ADR-0002`, `ADR-0006`, `ADR-0011`, `ADR-0012`, `ADR-0013`, `ADR-0014` ✅ |
| `TR-save-001` | A save/load round trip is deep-equal for every record kind under JSON-normalized numeric equivalence (including stringified 64-bit seeds and RNG state) | `ADR-0011`, `ADR-0002`, `ADR-0012` ✅ |
| `TR-save-002` | Hybrid SAVE_VERSION = 3 with exact-integer version validation, retired v2 refusal, fail-closed w_meta compatibility gates (map_version, provinces_version, world_data_version), and additive idempotent field migrations | `ADR-0011`, `ADR-0008`, `ADR-0012` ✅ |
| `TR-save-003` | Saves store a full WorldDB snapshot (20 baseline tables plus Phase C2 auctions) with game_seed and w_meta; static continent terrain, province shapes, catalogues, and authored history remain in assets/data | `ADR-0011`, `ADR-0008` ✅ |
| `TR-save-004` | Crash-safe Windows backup-swap (.tmp to .swap to target) slot persistence with 64 MiB read cap, <= 25 MiB snapshot and <= 2.0 s p95 off-main-thread save/load, rolling autosave, slot deletion, and validated 4-key frontend block | `ADR-0011`, `ADR-0006` ✅ |
| `TR-items-001` | About 200,000 items at 5,000 cultivators | `ADR-0014`, `ADR-0011` ✅ |
| `TR-power-001` | A season batch runs at most 10,000 fights off the main thread with no main-thread frame over 33 ms; the player's synchronous panel completes within 200 ms (AC-PR-51) | `ADR-0003`, `ADR-0014` ✅ |
| `TR-world-001` | At least 5,000 living cultivators (world_cultivators_min = 5,000; hard invariant never under 3,000); per-province and per-region work runs once a season | `ADR-0014`, `ADR-0008` ✅ |
| `TR-world-002` | World tick mean at most 150 ms and p99 at most 250 ms at 5,000 cultivators (AC-LW-26, provisional) | `ADR-0014` ✅ |
| `TR-world-003` | The season runs in one fixed order, S0 session rollover and WorldTicker steps S1 to S11 (preserving ADR-0008 one-season province lag), with every callee named | `ADR-0014`, `ADR-0008` ✅ |
| `TR-world-004` | Callee budgets inside the tick: sects at most 8 ms mean and 15 ms p99; ties S8b at most 7 ms p95; map at most 20 ms mean and 50 ms p95; provinces at most 5 ms (AC-PV-24) | `ADR-0014`, `ADR-0008` ✅ |
| `TR-config-001` | All runtime reads of assets/data/*.json pass through DataRegistry/GameData with fail-fast startup envelope validation (schema_version >= 1), recursive post-order freeze at session handoff, and pure-JSON atomic data.bin worker snapshots | `ADR-0012` ✅ |
| `TR-session-001` | Frontends reach the world only through GameSession; reads are copies that never write; a frontend runs at most one action or job at a time, off the main thread | `ADR-0006` ✅ |
| `TR-ui-002` | One tooltip chain with delay, lock, close grace and depth 5; keyboard open, Tab wrap and Esc routing; accessibility timing settings | `ADR-0005` ✅ |

## Owned Scenario Warnings

| Warning | Owner | Resolution & Verification Hook |
|---------|-------|--------------------------------|
| **W3** | `economy-designer` & `gameplay-programmer` | Lock and implement one unified `_workshop_fuel()` execution order (`alchemy → artifact → talisman` or pro-rata burn per `"pool:<sect_id>"`) inside `WorldMoney.season()` after `_baskets`. Verified via deterministic `WorldMoney.season()` unit test + Formula H `|gap| == 0` random property test. |

## Stories

| # | Story | Type | Status | ADR |
|---|-------|------|--------|-----|
| 001 | [WorldDB `"auctions"` Table, `SAVE_VERSION = 3` Round-Trip & Option A Appraisal Foundation](story-001-worlddb-auctions-table-and-option-a-appraisal-foundation.md) | Integration | Done | ADR-0011, ADR-0012, ADR-0002, ADR-0008 |
| 002 | [Tier-1 Shelves, `restock_raw` Hub Floor & Rule 18 `shelf_protected` Par Manuals](story-002-tier1-shelves-restock-raw-and-rule18-par-manuals.md) | Logic | Done | ADR-0002, ADR-0006, ADR-0012, ADR-0014 |
| 003 | [Tier-1 Pricing, Anti-Arbitrage Bounds, Bulk Slippage, *Phù Bảo* Resale & Access Guards](story-003-tier1-pricing-anti-arbitrage-bulk-and-access-guards.md) | Logic | Ready | ADR-0013, ADR-0006, ADR-0002, ADR-0012 |
| 004 | [Treasure Pavilion Desk (*Vạn Bảo Lâu*) — Instant Pawn, Showcase & Regional Vault](story-004-treasure-pavilion-desk-pawn-showcase-and-vault.md) | Logic | Ready | ADR-0002, ADR-0006, ADR-0011, ADR-0012 |
| 005 | [Tier-2 Direct NPC Barter (*Dĩ Vật Dịch Vật*) & Off-Thread `GameQuery.appraise_barter`](story-005-tier2-direct-npc-barter-and-off-thread-appraisal.md) | Integration | Ready | ADR-0006, ADR-0001, ADR-0002, ADR-0003, ADR-0013 |
| 006 | [Periodic Auctions — Staggered Schedule, `T−2` `"m"` Mirror Wave, End-of-`T` Auto-Resolve & Place Claim Box](story-006-periodic-auctions-mirror-wave-and-settlement.md) | Integration | Ready | ADR-0003, ADR-0014, ADR-0011, ADR-0002, ADR-0006 |
| 007 | [Unified `_workshop_fuel()` Order (`W3`) & Formula H `|gap| == 0` Conservation Property Test](story-007-unified-workshop-fuel-w3-and-formula-h-conservation.md) | Logic | Ready | ADR-0014, ADR-0008, ADR-0002, ADR-0012 |
| 008 | [Locked Ruling A3 400-Season Macro Sink Calibration (`AC-RE-37`) & 200-Season Solvency Gate (`AC-MK-15`)](story-008-locked-ruling-a3-macro-sink-calibration-and-solvency.md) | Config/Data | Ready | ADR-0014, ADR-0012, ADR-0008, ADR-0003 |
| 009 | [UI Prerequisites (`16 px` Lock Badge, `TooltipLayer` `CanvasLayer`, `spirit_stone_format`) & `MarketWindow`](story-009-ui-prerequisites-spirit-stone-format-and-market-window.md) | UI | Ready | ADR-0005, ADR-0006, ADR-0013, ADR-0012, ADR-0010 |
| 010 | [`BarterWindow` (Tier-1 & Tier-2 Tabs) & `AuctionHouse` Full-Screen UI](story-010-barter-window-and-auction-house-ui.md) | UI | Ready | ADR-0005, ADR-0006, ADR-0013, ADR-0010 |

## Definition of Done

- Every story implemented, reviewed and closed with `/story-done`
- All `30/30` acceptance criteria of `design/gdd/market.md` verified via passing GdUnit4 unit & integration tests, including 21-table (`"auctions"`) `SAVE_VERSION = 3` save/load round-trip
- `W3` unified `_workshop_fuel()` deterministic test and random conservation property test pass with Formula H `|gap| == 0` across crafts, auctions, upkeep, and deaths
- **Locked Ruling A3 Calibration Gate:** 400-season `tools/balance/world_sim.gd` probe (with `#16`/`#18`/`#19`/`#20`/`#47`/`#48` sinks active) passes **`AC-RE-37` (`−2%` to `+5%/year`)** with retained evidence in `production/qa/evidence/balance/`
- Release-export `WorldTicker.tick()` re-verified `<= 150 ms` mean / `<= 250 ms` p99 with S6 `BeastKeeper.npc_season()`, S7 auction/workshop sinks, and S10 `"m"` mirror wave active
- `MarketWindow`, `BarterWindow`, and `AuctionHouse` verified via run-and-observe with retained screenshots in `production/qa/evidence/`
