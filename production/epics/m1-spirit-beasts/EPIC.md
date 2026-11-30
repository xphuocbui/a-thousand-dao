# Epic: Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng)

> **Milestone**: M1 (Craft & Economy Redesigns + Locked Ruling A3 Sinks)
> **Layer**: Feature
> **GDD**: `design/gdd/spirit-beasts.md` (`#19`, Approved 2026-11-29)
> **UX Spec**: `design/ux/beasts-window.md` (Approved 2026-11-30)
> **Architecture Module**: Crafts — Spirit Beasts & Spirit Insects (`src/gameplay/creatures/`, `src/gameplay/world/`, `src/gameplay/combat/fight/`, `tools/design/combat_sim/`, `src/ui/windows/beasts_window.*`)
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-11-29`)
> **Status**: In Progress
> **Stories**: 9 stories (5 Done, 4 Ready, 0 Blocked)

## Overview

Completes the dual-engine Beast Taming (*Ngự Thú*, skill key `ngu_thu`) companion system across both **Spirit Beasts (*Linh Thú*)** and **Spirit Insects (*Linh Trùng*)**. For Spirit Beasts, upgrades runtime data to `creatures_linh_thu.json` `schema_version: 2` (8 canonical Beast Families with realm-scaled inline combat build hooks while preserving all 21 authored beasts in `world_history.json`), adds wild opt-in taming (`try_tame`), `beast_egg` hatching, `beast_lifespan`, pre-L67 player-beast skip in `WorldTicker`, `_pass_season` Step 13b companion tick (deleting legacy `_yearly()` `beasts.feed(player)` and enforcing same-turn `hatched_this_season`/`evolved_this_season`/`injured_this_season` guards plus rising-edge `closed_door` auto-stops), conserved `BeastKeeper.npc_season()` in S6 strictly after S2 `old_age_death`, `npc_death()` beast release & dead-beast erasure, Beast Advancement (*Thú Đột Phá*), Blood-Soul Contract (*Huyết Khế*) Natal Spirit Beast, mount travel bonuses, and Continue-mode `"succession"` companion holding.

For Spirit Insects, builds the 8-species colony catalogue (`creatures_linh_trung.json`, max 1 colony per `species_id` on `Character.insect_colonies`), `insect_brood` hatching, seasonal care modes (`breed`/`maintain`/`dormant` with upfront wake-up fee, `diet_credit`, `held_value`-guarded auto-feed, `3.5×` `stone_substitute`), 80%-cull Devouring Evolution (*Thôn Phệ Tiến Hóa*) & Swarm Sovereign (*Trùng Vương*) awakening, Divine Sense Swarm Control Budget (`B_swarm`) with exact share-weighted Hölder-conjugate multi-colony scaling & Overload Trim, Pack Resonance, and dual-engine GDScript/Python combat compilation (`FighterProfile.companions`). Adds the Cave Abode `beast_pen` (*Linh Thú Viên*) work, routes all feeding/tending/wake-up/evolution sinks via `MoneyLedger` (`cause: "craft_fuel"` → `burn_craft`), finalizes Capabilities `#16`/`#17` and all `#40` companion/taming modifiers, and delivers the approved `BeastsWindow` side panel (displaying `PlaceholderArt` for unpainted Phase D beast portraits).

### Explicit Non-Goals / Phase D Deferrals
- **Bounded procedural NPC companions (`80` beasts / `40` colonies, `npc_companions_enabled`)** and **Option A standalone `c.is_beast` `FighterCompiler` parity (`#24` Phases B3–B4)** belong strictly to **M2** (`m2-npc-builds`).
- **`#35` Guidance Layer beast/colony Advisor alerts** belong to **M2** (`m2-guidance-and-dao-do`).
- **Painting the 21 Spirit Beast portraits (`assets/portraits/`)** belongs strictly to **Phase D** (separate art session; M1 UI renders `PlaceholderArt`).
- **Full `.po` / Tier-2 overlay localization** belongs to **M3** (`m3-localization`); **audio cues** belong to **M3** (`m3-audio-integration`).

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|------------------|-------------|
| `ADR-0001: Combat Engine in Godot` | Companion & swarm compilation (`FighterProfile.companions`, `B_swarm` Hölder-conjugate split, inline hooks, Overload Trim, half-up `round_ms`) lands in both GDScript and Python with parity fixtures and `< 50 ms` fight budget. | HIGH |
| `ADR-0002: Random Streams` | Taming, advancement, evolution, breeding, and combat companion procs draw strictly from passed deterministic RNG streams (zero global RNG). | LOW |
| `ADR-0003: Fight-Based Power Ratings` | Companion build profiles serialize cleanly into `RatingService` / `FighterCompiler` build files without mutating `WorldDB` from workers. | MEDIUM |
| `ADR-0005: Tooltip Layer` | `BeastsWindow` slot caps, `B_swarm` load shares, upkeep `Breakdown`, lifespan countdowns, and lock badges register through `TooltipLayer.set_tip()` with `EscRouter` & AccessKit support. | HIGH |
| `ADR-0006: GameSession Facade & Frontend Rule` | All 1-season (`hatch_*`, `advance_beast`, `bind/unbind_natal_beast`, `tend_beast`, `evolve_swarm`) and 0-season companion management actions run through `GameSession`; `BeastsWindow` consumes pure-peek `GameQuery` deep copies. | MEDIUM |
| `ADR-0011: Save Format & WorldDB Persistence` | Persists `WorldDB` beast records, `Character.insect_colonies`, `beast_lifespan`, succession holding, and same-turn flags cleanly under `SAVE_VERSION = 3` additive round-trips. | MEDIUM |
| `ADR-0012: Data-Driven Config & Worker Snapshot Contract` | Loads `creatures_linh_thu.json` v2, `creatures_linh_trung.json`, new R3–R4 beast materials in `map_resources.json`, and `beast_pen` in `map_works.json` strictly through frozen `DataRegistry`/`GameData`. | MEDIUM |
| `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract` | Routes `companion_power_pct`, `companion_speed_pct`, repurposed `companion_health_pct` (Vitality/Endurance), `beast_slots`, `taming_chance`, `swarm_control_pct`, and Cap `#16`/`#17` `"bonus_slots"` through `StatSheet.build()`. | LOW |
| `ADR-0014: World Scale, Tick Order & Simulation Budget` | Places player Step 13b after `WorldTicker.tick()`, hoists `player_id` pre-L67 player-beast skip in S2, runs conserved `BeastKeeper.npc_season()` in S6 after S2 `old_age_death`, and preserves `<= 150 ms` mean / `<= 250 ms` p99 world-tick budget. | MEDIUM |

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
| `TR-save-001` | A save/load round trip is deep-equal for every record kind under JSON-normalized numeric equivalence (including stringified 64-bit seeds and RNG state) | `ADR-0011`, `ADR-0002`, `ADR-0012` ✅ |
| `TR-save-002` | Hybrid SAVE_VERSION = 3 with exact-integer version validation, retired v2 refusal, fail-closed w_meta compatibility gates (map_version, provinces_version, world_data_version), and additive idempotent field migrations | `ADR-0011`, `ADR-0012` ✅ |
| `TR-world-002` | World tick mean at most 150 ms and p99 at most 250 ms at 5,000 cultivators (AC-LW-26, provisional) | `ADR-0014` ✅ |
| `TR-world-003` | The season runs in one fixed order, S0 session rollover and WorldTicker steps S1 to S11 (preserving ADR-0008 one-season province lag), with every callee named | `ADR-0014` ✅ |
| `TR-world-004` | Callee budgets inside the tick: sects at most 8 ms mean and 15 ms p99; ties S8b at most 7 ms p95; map at most 20 ms mean and 50 ms p95; provinces at most 5 ms (AC-PV-24) | `ADR-0014` ✅ |
| `TR-session-001` | Frontends reach the world only through GameSession; reads are copies that never write; a frontend runs at most one action or job at a time, off the main thread | `ADR-0006` ✅ |
| `TR-ui-002` | One tooltip chain with delay, lock, close grace and depth 5; keyboard open, Tab wrap and Esc routing; accessibility timing settings | `ADR-0005` ✅ |

## Owned Scenario Warnings

None directly owned in `W1–W10` *(consumes M0 `W5` `_yearly()` vs. `MoneyLedger.open_season()` boundary by deleting legacy `_yearly()` `beasts.feed(player)` and running Step 13b after `WorldTicker.tick()`, and participates in M1 `W3` Formula H `burn_craft` sink conservation)*.

## Definition of Done

- Every story implemented, reviewed and closed with `/story-done`
- All `28/28` acceptance criteria of `design/gdd/spirit-beasts.md` verified via passing GdUnit4 unit/integration tests and Python combat parity fixtures (`tests/parity/fixtures/`)
- Conserved `BeastKeeper.npc_season()` and player companion sinks pass Formula H `|gap| == 0` conservation tests, and S6 tick budget (`<= 20 ms` mean / `<= 50 ms` p95) holds at `>= 5,000` cultivators
- `SAVE_VERSION = 3` save/load round-trip passes for `WorldDB` beasts, `insect_colonies`, `beast_lifespan`, and Continue-mode succession holding
- `BeastsWindow` verified via run-and-observe (using `PlaceholderArt` for unpainted beast portraits) with retained screenshots in `production/qa/evidence/`

## Stories

| # | Story | Type | Status | ADR |
|---|-------|------|--------|-----|
| 001 | [Companion Data v2 Schemas, Material Catalogue & Data-Lint Gate](story-001-companion-data-v2-and-supply-pipeline.md) | Config/Data | Done | ADR-0012, ADR-0001 |
| 002 | [Continent-11 Supply, Market Companion Hooks & Cave Abode Beast Pen](story-002-continent-supply-market-and-abode-beast-pen.md) | Integration | Done | ADR-0012, ADR-0014, ADR-0002 |
| 003 | [Spirit Beast v2 Lifecycle, Blood-Soul Contract, Mounts & Advancement](story-003-spirit-beast-lifecycle-contract-and-advancement.md) | Logic | Done | ADR-0002, ADR-0013, ADR-0012 |
| 004 | [Step 13b Companion Tick, WorldTicker Pre-L67 Skip & Conserved NPC Upkeep](story-004-step-13b-world-ticker-and-npc-beast-upkeep.md) | Integration | Ready | ADR-0014, ADR-0002, ADR-0006, ADR-0012 |
| 005 | [Spirit Insect Colonies, Swarm Budget, Care Modes & Devouring Evolution](story-005-spirit-insect-colonies-care-and-devouring-evolution.md) | Logic | Done | ADR-0002, ADR-0013, ADR-0012, ADR-0014 |
| 006 | [Companion & Swarm Combat Integration, F6 Outcomes & GDScript/Python Parity](story-006-companion-combat-compilation-and-dual-engine-parity.md) | Integration | Done | ADR-0001, ADR-0002, ADR-0003, ADR-0013 |
| 007 | [Continue-Mode Succession Holding, Companion Release, Codex & Save/Load v3 Round-Trip](story-007-succession-holding-death-release-and-save-roundtrip.md) | Integration | Ready | ADR-0011, ADR-0006, ADR-0002 |
| 008 | [GameSession Companion Commands, Pure-Peek GameQuery & Advisor v2 Migration](story-008-game-session-actions-and-game-query-beasts.md) | Integration | Ready | ADR-0006, ADR-0013, ADR-0002, ADR-0014 |
| 009 | [BeastsWindow Side Panel, Z7 Material Picker, PlaceholderArt & Companion UI Touchpoints](story-009-beasts-window-ui-picker-and-companion-touchpoints.md) | UI | Ready | ADR-0005, ADR-0006, ADR-0013 |
