# Epic: Talismans (Phù Lục / Phù Đạo)

> **Milestone**: M1 (Craft & Economy Redesigns + Locked Ruling A3 Sinks)
> **Layer**: Feature
> **GDD**: `design/gdd/talismans.md` (`#18`, Approved 2026-11-29)
> **UX Spec**: `design/ux/talisman-screen.md` (Approved 2026-11-30)
> **Architecture Module**: Crafts — Talismans (`src/gameplay/crafting/`, `src/gameplay/combat/fight/`, `tools/design/combat_sim/`, `src/ui/screens/talisman_screen.*`, cross-screen touchpoints)
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-11-29`)
> **Status**: In Progress
> **Stories**: 8 stories (1 Done, 7 Ready, 0 Blocked)

## Overview

Replaces the 4-entry Talisman stub with the full *Phù Đạo* (`phu_luc`) system across all five realm tiers (`0..4`) and four categories: **Slotted Combat Art Talismans** (*chiến phù*, 0-spiritual-power guarded bursts scaled natively on Combat's `U_r[tier]` ladder across attack/over-time, cast-ward `W4_tal`, and deterministic cleanse slips with post-fight `p_keep` stock rolls and universal deduction order), **Fight-Start Preparation Talismans** (opt-in L4/W4/B4 payloads on Foreseen/Ambush prep overlays), **World & Breakthrough Utility Talismans** (*Phá Cảnh Phù*, *Thần Hành Phù*, *Ẩn Thân Phù*, *Súc Địa Phù* including opt-in travel departure toggles), and **Talisman Treasures (*Phù Bảo*)** — multi-season stepped sealing (`seal_phu_bao` in `time-and-turn.md` Rules 3 & 7 with non-cancelling `sealing_job` in `to_dict()`, escrowed `reserved_ink`/`reserved_items`, `Sealing Exhaustion`, and 3-charge cross-realm combat execution with Safety Latch, windup channel, and `qi_use`/blood-essence ignition).

Adds the **8 R2–R4 prerequisite materials** to `assets/data/items_materials.json` and `assets/data/map_resources.json` with verified Continent 11 `S_own > 0` regional sourcing, integrates the Cave Abode Spirit-Brush Altar (`talisman_altar`, *Phù Án*) with non-stacking home-vs-sect venue rules and `MoneyLedger.player_pay(..., "burn_craft")` accounting, closes all five Modifier System talisman keys (`talisman_power_pct`, `talisman_keep_pct`, `talisman_stock`, `talisman_ink_pct`, `talisman_success`), enforces dual-engine GDScript/Python combat parity (`ADR-0001`), resolves `W1` (`reserved_ink` restoration on death & multi-wave `run_pb_charges`), and delivers the approved `TalismanScreen` workbench plus all cross-screen touchpoints (`CombatTab`, Fight Preparation, Fight Screen, `InventoryWindow`, Breakthrough Preview, Travel Departure, Event Cards, Z5 Sealing Progress).

### Explicit Non-Goals / Phase D Deferrals
- **NPC `phu_luc`/`talisman_maker` real-fight talisman pouches (`#24` Phase B4)** belong strictly to **M2** (`m2-npc-builds`).
- **Ambush/Blind enemy *Phù Bảo*/pouch qualitative caution chip (`W6`)** and `#18` Advisor alerts belong to **M2** (`m2-guidance-and-dao-do`).
- **Full `.po` / Tier-2 overlay localization** belongs to **M3** (`m3-localization`); M1 UI uses clean semantic string boundaries ready for M3 extraction.
- **Audio cues** belong to **M3** (`m3-audio-integration`).

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|------------------|-------------|
| `ADR-0001: Combat Engine in Godot` | Combat talisman execution, cast-ward `W4_tal`, deterministic cleanse, and *Phù Bảo* windup/charges land simultaneously in pure `RefCounted` GDScript and Python (`tools/design/combat_sim/`) with parity fixtures and `< 50 ms` fight budget. | HIGH |
| `ADR-0002: Random Streams` | Drawing, sealing, `p_keep`, and combat cleanse rolls use passed deterministic RNG streams (zero global RNG; unshifted cleanse rolls on Combat's Formulas I stream). | LOW |
| `ADR-0005: Tooltip Layer` | `TalismanScreen` and cross-screen touchpoints route all odds, ink `Breakdown`, payload, and lock-reason tooltips through `TooltipLayer.set_tip()` with `EscRouter` & AccessKit support. | HIGH |
| `ADR-0006: GameSession Facade & Frontend Rule` | Drawing, stepped `seal_phu_bao` multi-season jobs, pattern learning, and pouch/departure toggles run through `GameSession` actions/jobs; previews read strictly through pure-peek `GameQuery` copies. | MEDIUM |
| `ADR-0007: Frontend's Own Block in Save Files` | UI-only focus/talisman convenience states stay cleanly inside the validated 4-key `"frontend"` save block rather than polluting simulation state. | LOW |
| `ADR-0011: Save Format & WorldDB Persistence` | Persists `sealing_job` (without cancelling in `to_dict()`/`shutdown()`), `reserved_ink`, `reserved_items`, *Phù Bảo* charges, and slotted pouches under `SAVE_VERSION = 3` additive round-trip. | MEDIUM |
| `ADR-0012: Data-Driven Config & Worker Snapshot Contract` | Loads talisman catalogues, the 8 new R2–R4 materials in `items_materials.json`/`map_resources.json`, and `talisman_altar` in `map_works.json` strictly through frozen `DataRegistry`/`GameData`. | MEDIUM |
| `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract` | Finalizes all five `#40` talisman modifiers inside `StatSheet.build()`, routes structured `Breakdown` steps to UI, and respects `Ladder` realm-tier gates. | LOW |
| `ADR-0014: World Scale, Tick Order & Simulation Budget` | Preserves stepped `seal_phu_bao` Formula I rating budgets and `S0` rollover ordering without per-NPC `StatSheet` calls inside `WorldTicker.tick()`. | MEDIUM |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| `TR-sim-001` | Everything is deterministic from the seed: the same seed and actions give the same life | `ADR-0002`, `ADR-0001`, `ADR-0006`, `ADR-0011`, `ADR-0012`, `ADR-0013`, `ADR-0014` ✅ |
| `TR-combat-001` | Combat uses no clock, no engine nodes and no global state; it runs headless | `ADR-0001` ✅ |
| `TR-combat-002` | One full fight resolves under 50 ms in a headless export build | `ADR-0001` ✅ |
| `TR-effects-001` | Effects are validated JSON records | `ADR-0001`, `ADR-0012` ✅ |
| `TR-modifiers-001` | Every stat total comes from one provider interface that returns a Breakdown | `ADR-0013`, `ADR-0001` ✅ |
| `TR-stats-001` | Character Stats' provider interface is the single stability point (about 20 dependents) | `ADR-0013` ✅ |
| `TR-config-001` | All runtime reads of assets/data/*.json pass through DataRegistry/GameData with fail-fast startup envelope validation (schema_version >= 1), recursive post-order freeze at session handoff, and pure-JSON atomic data.bin worker snapshots | `ADR-0012` ✅ |
| `TR-save-001` | A save/load round trip is deep-equal for every record kind under JSON-normalized numeric equivalence (including stringified 64-bit seeds and RNG state) | `ADR-0011`, `ADR-0002`, `ADR-0007`, `ADR-0012` ✅ |
| `TR-save-002` | Hybrid SAVE_VERSION = 3 with exact-integer version validation, retired v2 refusal, fail-closed w_meta compatibility gates (map_version, provinces_version, world_data_version), and additive idempotent field migrations | `ADR-0011`, `ADR-0012` ✅ |
| `TR-world-003` | The season runs in one fixed order, S0 session rollover and WorldTicker steps S1 to S11 (preserving ADR-0008 one-season province lag), with every callee named | `ADR-0014` ✅ |
| `TR-session-001` | Frontends reach the world only through GameSession; reads are copies that never write; a frontend runs at most one action or job at a time, off the main thread | `ADR-0006` ✅ |
| `TR-ui-002` | One tooltip chain with delay, lock, close grace and depth 5; keyboard open, Tab wrap and Esc routing; accessibility timing settings | `ADR-0005` ✅ |

## Owned Scenario Warnings

| Warning | Owner | Resolution & Verification Hook |
|---------|-------|--------------------------------|
| **W1** | `gameplay-programmer` (+ `economy-designer`) | Restore `reserved_ink` onto both `p_rec["linh_thach"]` and live `player.linh_thach` strictly before `_settle_player_purse`, and track `run_pb_charges` across multi-wave Heavenly Tribulations (deducting strictly before `_end_life()` / `db.items_on_death`). Verified via dedicated GdUnit4 unit & integration tests. |

## Definition of Done

- Every story implemented, reviewed and closed with `/story-done`
- All `19/19` acceptance criteria of `design/gdd/talismans.md` verified via passing GdUnit4 unit/integration tests and Python combat parity fixtures (`tests/parity/fixtures/`)
- All 8 new R2–R4 prerequisite materials pass Continent 11 `S_own > 0` regional sourcing verification
- `W1` tests pass for death-time `reserved_ink` restoration and multi-wave `run_pb_charges` deduction before `_end_life()` / `db.items_on_death`
- Non-cancelling `sealing_job` passes `SAVE_VERSION = 3` save/load round-trip and `MoneyLedger` `burn_craft` Formula H `|gap| == 0` checks
- `TalismanScreen` and key cross-screen touchpoints (Combat Pouch, Fight Prep Safety Latch, Travel Departure toggles) verified via run-and-observe with retained screenshots in `production/qa/evidence/`

## Stories

| # | Story | Type | Estimate | Status | ADR |
|---|-------|------|----------|--------|-----|
| 001 | [Talisman Data Catalogue, 8 R2–R4 Materials Sourcing & Stat Modifiers](story-001-data-catalogue-modifiers-and-materials.md) | Config/Data | M | Done | ADR-0012, ADR-0013 |
| 002 | [Slip Crafting Engine, Smart-Default Picker, Altar & MoneyLedger](story-002-slip-crafting-engine-and-ledger.md) | Logic | L | Ready | ADR-0002, ADR-0013, ADR-0012, ADR-0014 |
| 003 | [Phù Bảo Stepped Sealing, Non-Cancelling `sealing_job`, W1 Death Escrow & Save/Load](story-003-phu-bao-sealing-escrow-and-save.md) | Integration | L | Ready | ADR-0011, ADR-0006, ADR-0014, ADR-0002 |
| 004 | [Slotted Combat Talismans, Fight-Start Prep, Phù Bảo Combat & Dual-Engine Parity](story-004-combat-pouch-and-dual-engine-parity.md) | Logic | L | Ready | ADR-0001, ADR-0002, ADR-0013 |
| 005 | [Heavenly Tribulation Multi-Wave (`W1` `run_pb_charges`) & Regional Economy / Collector Resale](story-005-tribulation-multiwave-and-economy.md) | Integration | M | Ready | ADR-0002, ADR-0014, ADR-0011, ADR-0012 |
| 006 | [Travel Departure Toggles (`suc_dia`/`an_than`), Breakthrough & Event Utility Integration](story-006-travel-breakthrough-and-event-utilities.md) | Integration | M | Ready | ADR-0002, ADR-0006, ADR-0013 |
| 007 | [TalismanScreen Workshop UI, `GameQuery` Pure Reads & `TurnController` Focus](story-007-talisman-screen-workshop-ui.md) | UI | L | Ready | ADR-0005, ADR-0006, ADR-0007, ADR-0010 |
| 008 | [Cross-Screen Talisman Touchpoints UI (Combat Pouch, Fight Prep/Screen, Inventory, Breakthrough, Travel, Events)](story-008-cross-screen-talisman-touchpoints-ui.md) | UI | L | Ready | ADR-0005, ADR-0006, ADR-0010 |
