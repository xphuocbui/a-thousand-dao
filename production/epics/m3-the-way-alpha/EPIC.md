# Epic: The Way — Scoped Alpha Subset (Đạo)

> **Milestone**: M3 (Localization, Audio & Scoped Alpha `#39` The Way)
> **Layer**: Core *(shared skill-point pool & StatSheet/Combat integration; Way graph data & UI span Feature/Presentation)*
> **GDD**: `design/gdd/dao.md` (`#39`, In Review — Locked Ruling A1 synced 2026-11-29)
> **UX Spec**: Way selection/unlock & graph UI spec *(to be authored/extended on `design/ux/dao-do-screen.md` in M3 after pre-code ADR)*
> **Architecture Module**: Core/Feature — The Way Graph Loader, Shared-Point Pool & Combat/Rating Parity (`assets/data/dao.json`, `src/gameplay/dao/`, `src/gameplay/character/stat_sheet.gd`, `src/gameplay/combat/fight/`, `tools/design/combat_sim/`, `src/ui/screens/`)
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-11-29`)
> **Status**: Blocked — pre-code ADR required (`TR-dao-001`)
> **Stories**: Not yet created — run `/architecture-decision the-way-94-way-graph-loader` first, then `/create-stories m3-the-way-alpha`

## Overview

Delivers the complete end-to-end architecture and mechanics of **System `#39` The Way (*Đạo*)**, scoped to **10–15 flagship Ways** (~150 nodes each) for the **Alpha Milestone** so small-team execution proves the full Way loop, build synergies, and capstones without blocking Alpha on authoring all 94 catalogue Ways (~14,000 nodes). **Mandatory Pre-Code Gate:** before any implementation story begins, Story 0 / pre-epic work MUST author and ratify **`/architecture-decision the-way-94-way-graph-loader`** closing **`TR-dao-001`** (`docs/architecture/architecture-review-2026-11-29.md:128–131, 243`).

Once the ADR is Accepted, implements: (1) the data-driven `assets/data/dao.json` graph loader (`110–170` nodes per Way, validated through frozen `DataRegistry`/`GameData`), (2) Event-driven Way glimpse/selection (`3` offered, pick `1`, max `4` Daos per life — one glimpse per realm) and Way graph unlock UI, (3) **shared skill-point pool enforcement** with `#10` Đạo Đồ under **Locked Ruling A1** (`dao_node_cost = 2`, `dao_premium = 1.0`, guaranteeing exact W/pt parity with `#10` so Ways earn their points through unique Effects and capstones rather than 2× flat stat inflation), (4) `SAVE_VERSION = 3` additive persistence for unlocked Ways and open Way nodes, (5) `StatSheet.build()` Phase 8 integration plus dual-engine GDScript/Python `FighterCompiler`/`EffectRunner` & `RatingService` parity for Way Effects and capstones (including Core Formation+ NPC Way assignment), and (6) **10–15 flagship Ways** covering the Sword pilot, at least 1 flagship Way per base element (Metal, Wood, Water, Fire, Earth), and key variant/utility/capstone archetypes.

### Explicit Non-Goals / Phase D Deferrals
- **Remaining ~79–84 of the 94 catalogue Ways** are authored and rolled out in **Phase D** post-Alpha content expansion waves using the M3 pipeline (never blocking Alpha).
- **Do NOT write any `#39` gameplay or loader code before `/architecture-decision the-way-94-way-graph-loader` is `Accepted` (`TR-dao-001`).**
- **Full `zh_CN`/`zh_TW` Way prose translations** stay in **Phase D**.

## Governing ADRs

> **⚠️ Mandatory Pre-Code ADR Gate:** `/architecture-decision the-way-94-way-graph-loader` MUST be authored and `Accepted` before starting implementation stories for `TR-dao-001`.

| ADR | Decision Summary | Engine Risk |
|-----|------------------|-------------|
| `ADR-0001: Combat Engine in Godot` | Way combat Effects and capstones compile through the single shared JSON Effect vocabulary (`combat_effects.json`) in both GDScript and Python with parity fixtures and `< 50 ms` fight budget. | HIGH |
| `ADR-0002: Random Streams` | Way glimpse offers and Core Formation+ NPC Way assignment draw strictly from passed deterministic RNG / keyed streams (zero global RNG). | LOW |
| `ADR-0003: Fight-Based Power Ratings` | Way stat lines, Effects, and capstones compile into `FighterCompiler` build files and `RatingService` worker snapshots cleanly without mutating `WorldDB`. | MEDIUM |
| `ADR-0004: Đạo Đồ from the Drawn Map` | Governs the shared skill-point pool contract between `#10` Đạo Đồ (`1 pt/node`) and `#39` The Way (`dao_node_cost = 2`, `dao_premium = 1.0`, Locked Ruling A1) without modifying the frozen v5 Đạo Đồ map. | LOW |
| `ADR-0005: Tooltip Layer` | Way glimpse cards, graph node tooltips, and capstone rule explanations register through `TooltipLayer.set_tip()` with structured `Breakdown` steps, `EscRouter`, and AccessKit support. | HIGH |
| `ADR-0006: GameSession Facade & Frontend Rule` | Way glimpse selection and node unlocks execute as `GameSession` actions off-thread via `BackgroundCall`; Way graph UI reads strictly through pure-peek `GameQuery` deep copies. | MEDIUM |
| `ADR-0011: Save Format & WorldDB Persistence` | Persists unlocked Ways and opened Way node IDs via additive `SAVE_VERSION = 3` fields with deep-equal JSON round-trips (no `SAVE_VERSION = 4` bump). | MEDIUM |
| `ADR-0012: Data-Driven Config & Worker Snapshot Contract` | Loads `assets/data/dao.json` strictly through `DataRegistry`/`GameData` with `schema_version >= 1`, recursive post-order `freeze()`, and pure-JSON atomic `data.bin` inclusion. | MEDIUM |
| `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract` | Injects Way node modifiers inside `StatSheet.build()` Phase 8 with exact integer-grid quantization, structured `Breakdown` attribution, and `Ladder` realm-glimpse bounds. | LOW |

## GDD Requirements

> ⚠️ **1 untraced requirement (`TR-dao-001`) has no Accepted ADR.** Implementation stories for `TR-dao-001` are **Blocked** until `/architecture-decision the-way-94-way-graph-loader` is Accepted and `docs/architecture/control-manifest.md` is updated.

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| `TR-dao-001` | 94 Ways, each a graph of about 150 nodes | ❌ No ADR (pre-code M3 ADR required before implementation) |
| `TR-dao-002` | The 8,051-node (7,289 Dao marks) Dao Do tree loads from the frozen v5 drawn map file, with its tree Effects run in both engines | `ADR-0004` ✅ |
| `TR-effects-001` | Effects are validated JSON records | `ADR-0001`, `ADR-0012` ✅ |
| `TR-modifiers-001` | Every stat total comes from one provider interface that returns a Breakdown | `ADR-0013`, `ADR-0001` ✅ |
| `TR-stats-001` | Character Stats' provider interface is the single stability point (about 20 dependents) | `ADR-0013` ✅ |
| `TR-combat-001` | Combat uses no clock, no engine nodes and no global state; it runs headless | `ADR-0001` ✅ |
| `TR-combat-002` | One full fight resolves under 50 ms in a headless export build | `ADR-0001` ✅ |
| `TR-save-001` | A save/load round trip is deep-equal for every record kind under JSON-normalized numeric equivalence (including stringified 64-bit seeds and RNG state) | `ADR-0011`, `ADR-0002`, `ADR-0012` ✅ |
| `TR-save-002` | Hybrid SAVE_VERSION = 3 with exact-integer version validation, retired v2 refusal, fail-closed w_meta compatibility gates (map_version, provinces_version, world_data_version), and additive idempotent field migrations | `ADR-0011`, `ADR-0012` ✅ |
| `TR-config-001` | All runtime reads of assets/data/*.json pass through DataRegistry/GameData with fail-fast startup envelope validation (schema_version >= 1), recursive post-order freeze at session handoff, and pure-JSON atomic data.bin worker snapshots | `ADR-0012` ✅ |
| `TR-sim-001` | Everything is deterministic from the seed: the same seed and actions give the same life | `ADR-0002`, `ADR-0001`, `ADR-0006`, `ADR-0011`, `ADR-0012`, `ADR-0013` ✅ |

## Owned Scenario Warnings

None directly owned in `W1–W10`.

## Definition of Done

- **Pre-Code Gate Cleared:** `/architecture-decision the-way-94-way-graph-loader` is `Accepted`, closing `TR-dao-001`, and `docs/architecture/control-manifest.md` is regenerated
- Every story implemented, reviewed and closed with `/story-done`
- **10–15 flagship Ways** (Sword pilot + at least 1 per base element + key variant/utility/capstone archetypes) pass `dao.json` schema validation and **Locked Ruling A1** (`dao_node_cost = 2`, `dao_premium = 1.0` exact W/pt parity) checks
- Automated GdUnit4 unit/integration tests and Python combat parity fixtures pass for Way selection, shared-point unlocks, `StatSheet` Phase 8 aggregation, Way capstones, `RatingService` compilation, and `SAVE_VERSION = 3` save/load round-trips
- Way selection & graph UI verified via run-and-observe with retained screenshots in `production/qa/evidence/`, and `[preset.1] "Windows Desktop"` release export boots cleanly with `dao.json` packaged
