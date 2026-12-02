# Epic: The Way — Scoped Alpha Subset (Đạo)

> **Milestone**: M3 (Localization, Audio & Scoped Alpha `#39` The Way)
> **Layer**: Core *(shared skill-point pool & StatSheet/Combat integration; Way graph data & UI span Feature/Presentation)*
> **GDD**: `design/gdd/dao.md` (`#39`, In Review — Locked Ruling A1 synced 2026-11-29)
> **UX Spec**: `design/ux/dao-do-view.md` (Approved 2026-11-30; `D1` Tab bar reservation for `#39` The Way)
> **Architecture Module**: Core/Feature/Presentation — The Way 94-Way Graph Loader, Shared-Point Pool, Combat/Rating Parity & UI (`assets/data/dao.json`, `src/gameplay/dao/dao_way.gd`, `src/gameplay/character/stat_sheet.gd`, `src/gameplay/combat/fight/`, `tools/design/combat_sim/`, `src/ui/dao_do/`)
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-12-02`)
> **Status**: Done (2026-12-02 — pre-code ADR gate `ADR-0016` Accepted `390e7b6d9`, closing `TR-dao-001`, flagged for morning user review)
> **Stories**: 4 sequential stories (`4/4 Done`, `story-001` through `story-004`)

## Overview

Delivers the complete end-to-end architecture and mechanics of **System `#39` The Way (*Đạo*)**, scoped to **12 flagship Ways** (`110–170` nodes each, using the exact 94-Way production schema) for the **Alpha Milestone** so small-team execution proves the full Way loop, build synergies, and capstones without blocking Alpha on authoring all 94 catalogue Ways (~14,100 nodes). **Pre-Code Gate Cleared:** `docs/architecture/adr-0016-the-way-94-way-graph-loader.md` (`ADR-0016`, `Accepted` 2026-12-02 under overnight Milestone 3 authorization, flagged for morning user review) closes **`TR-dao-001`** (`docs/architecture/architecture-review-2026-11-29.md:128–131, 243`).

Implements across 4 clean sequential stories:
1. **`story-001`**: Flat-indexed `assets/data/dao.json` (`schema_version: 1`, 12 flagship Ways covering Sword pilot `kiem` + 1 flagship per 5 base elements [`kim`, `moc`, `thuy`, `hoa`, `tho`] + 6 variant/utility/capstone archetypes [`loi`, `am_duong`, `thoi`, `can_khon`, `hon`, `nghich`], `dao_open_min >= 6`, Locked Ruling A1 W/pt parity), `src/gameplay/dao/dao_way.gd` graph loader & validator, `tools/design/dao/lint_dao.py`, and 94-Way `< 15 ms` / `<= 4 MB` stress verification.
2. **`story-002`**: `Character` additive `SAVE_VERSION = 3` Way fields (`ways_unlocked`, `way_nodes_open`, `way_glimpses_used`), unified shared skill-point pool with `#10` Đạo Đồ & Side-Trees (`dao_node_cost = 2`, `dao_premium = 1.0`, no respec except data-removal refund), Event Engine `dao_glimpse` deterministic keyed offer (`3` offered, pick `1`, max `4`/life), `GameSession` actions (`way_pick_glimpse`, `way_apply`, `pending_way_glimpse`), pure-peek `GameQuery.dao_ways()`, `StatSheet.build()` Phase 8 `KIND_WAY` integration + structured `Breakdown`, and `Advisor` `#39` hooks.
3. **`story-003`**: Way combat Effects & capstones wired through validated `assets/data/combat_effects.json` + single C++17 `FightCore` (`ADR-0015`, zero engine forks) + `FighterCompiler` + `RatingService.build_sig(p)` parity + deterministic Core Formation+ NPC Way assignment (`Formulas D3` `P_npc` / `power_mult`) + GdUnit4 & Python `test_engine.py` / `parity_export.py` parity.
4. **`story-004`**: Activation of the reserved 3rd `D1` `The Way` (*Đạo*) tab in `DaoDoScreen` (`src/ui/dao_do/way_graph_view.gd`), `WayGlimpseModal`, `TooltipLayer` capstone/rival/marginal-gain breakdowns, `Loc`-ready keys, and 4 visually inspected windowed screenshots at `1280×720` and `1920×1080`.

### Explicit Non-Goals / Phase D Deferrals
- **Remaining ~82 of the 94 catalogue Ways** are authored and rolled out in **Phase D** post-Alpha content expansion waves as pure data additions to `assets/data/dao.json` + `combat_effects.json` (never blocking Alpha).
- **Full `zh_CN`/`zh_TW` Way prose translations** and `.po`/overlay catalog files stay in `m3-localization` / **Phase D** (zero file collisions with `m3-localization`).

## Stories

| # | Story | Layer | Type | Status | Depends On |
|---|---|---|---|---|---|
| 001 | [`story-001-dao-graph-schema-loader-and-12-flagship-ways.md`](story-001-dao-graph-schema-loader-and-12-flagship-ways.md) | Feature | Config/Data | Done (`9eea5aa42`) | `ADR-0016` |
| 002 | [`story-002-shared-point-pool-glimpse-persistence-and-statsheet.md`](story-002-shared-point-pool-glimpse-persistence-and-statsheet.md) | Core | Integration | Done (`1b0f82686`) | `story-001` |
| 003 | [`story-003-way-combat-effects-capstones-rating-and-npc-assignment.md`](story-003-way-combat-effects-capstones-rating-and-npc-assignment.md) | Core | Integration | Done (`127e3c6ba`) | `story-002` |
| 004 | [`story-004-the-way-tab-glimpse-ui-and-visual-verification.md`](story-004-the-way-tab-glimpse-ui-and-visual-verification.md) | Presentation | UI | Done (`ae49508fb`) | `story-003` |

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|------------------|-------------|
| `ADR-0016: The Way 94-Way Graph Loader, Shared-Pool Persistence & Combat/UI Contract` | Governs the flat-indexed `assets/data/dao.json` (`schema_version: 1`) 94-Way schema (scoped to 12 flagship Ways for Alpha), `DaoWay` weak-cached O(1) loader (`< 15 ms`, `<= 4 MB`), shared point pool under Locked Ruling A1 (`dao_node_cost = 2`, `dao_premium = 1.0`), keyed `dao_glimpse` RNG, additive `SAVE_VERSION = 3` persistence, `StatSheet` Phase 8 `KIND_WAY`, single C++17 `FightCore` compilation, `RatingService.build_sig(p)`, Core Formation+ NPC Formulas D3, and `DaoDoScreen` `D1` Tab 3 + `WayGlimpseModal`. | LOW (data/sim) / HIGH (UI AccessKit inherited from `ADR-0005`) |
| `ADR-0001: Combat Engine in Godot` | Way combat Effects and capstones compile through the single shared JSON Effect vocabulary (`combat_effects.json`) with parity fixtures and `< 50 ms` fight budget. | HIGH |
| `ADR-0015: Native Fight Core (C++ GDExtension)` | Single C++17 combat engine (`native/fight_core/src/` shared by Godot `FightCore`/`NativeLibrary` and Python `fight_core_py`); zero new engine forks; any new generic op lands once in C++ + packer alignment + golden snapshots. | HIGH |
| `ADR-0002: Random Streams` | Way glimpse offers (`"dao_offer:<seed>:<cid>:<realm>"`) and Core Formation+ NPC Way assignment (`"npc_dao:<seed>:<npc_id>:<realm>"`) draw strictly from deterministic keyed RNG streams (zero global RNG, never `stable_hash % N`). | LOW |
| `ADR-0003: Fight-Based Power Ratings` | Way stat lines, Effects, capstones, and NPC `power_mult` compile into `FighterCompiler` build files and `RatingService.build_sig(p)` cleanly without mutating `WorldDB`. | MEDIUM |
| `ADR-0004: Đạo Đồ from the Drawn Map` | Governs the shared skill-point pool contract between `#10` Đạo Đồ (`1 pt/node`), Side-Trees (`1 pt/rank`), and `#39` The Way (`dao_node_cost = 2`, `dao_premium = 1.0`, Locked Ruling A1) without modifying the frozen v5 Đạo Đồ map. | LOW |
| `ADR-0005: Tooltip Layer` | Way glimpse cards, graph node tooltips, and capstone/rival/marginal-gain breakdowns register through `TooltipLayer.set_tip()` with structured `Breakdown` steps, `EscRouter`, and AccessKit `LIVE_POLITE`. | HIGH |
| `ADR-0006: GameSession Facade & Frontend Rule` | Way glimpse selection (`way_pick_glimpse`) and node unlocks (`way_apply`) execute as `GameSession` actions off-thread via `BackgroundCall`; Way UI reads strictly through pure-peek deep-copied `GameQuery.dao_ways(s)`. | MEDIUM |
| `ADR-0010: String Externalization, Localization & TextNorm` | UI labels stay cleanly structured for `Loc` follow-up, search folding routes through Foundation `TextNorm.fold()`, and text/IME guards use `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`. | HIGH |
| `ADR-0011: Save Format & WorldDB Persistence` | Persists `ways_unlocked`, `way_nodes_open`, `way_glimpses_used`, and `pending_way_glimpse` via additive `SAVE_VERSION = 3` fields with deep-equal JSON round-trips and idempotent removal-refund migration (no `SAVE_VERSION = 4` bump). | MEDIUM |
| `ADR-0012: Data-Driven Config & Worker Snapshot Contract` | Loads `assets/data/dao.json` strictly through `DataRegistry`/`GameData` with `schema_version >= 1`, recursive post-order `freeze()`, and pure-JSON atomic `data.bin` inclusion. | MEDIUM |
| `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract` | Injects Way node modifiers inside `StatSheet.build()` Phase 8 (`KIND_WAY`) with exact integer-grid quantization, `O(1)` empty fast-exit, structured `Breakdown` attribution (`"The Way: <way> — <node>"`), and `Ladder` realm-glimpse bounds. | LOW |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| `TR-dao-001` | 94 Ways, each a graph of about 150 nodes | `ADR-0016` ✅ |
| `TR-dao-002` | The 8,051-node (7,289 Dao marks) Dao Do tree loads from the frozen v5 drawn map file, with its tree Effects run in both engines | `ADR-0004`, `ADR-0015` ✅ |
| `TR-effects-001` | Effects are validated JSON records | `ADR-0001`, `ADR-0012`, `ADR-0015`, `ADR-0016` ✅ |
| `TR-modifiers-001` | Every stat total comes from one provider interface that returns a Breakdown | `ADR-0013`, `ADR-0001`, `ADR-0016` ✅ |
| `TR-stats-001` | Character Stats' provider interface is the single stability point (about 20 dependents) | `ADR-0013`, `ADR-0016` ✅ |
| `TR-combat-001` | Combat uses no clock, no engine nodes and no global state; it runs headless | `ADR-0001`, `ADR-0015` ✅ |
| `TR-combat-002` | One full fight resolves under 50 ms in a headless export build | `ADR-0001`, `ADR-0015` ✅ |
| `TR-save-001` | A save/load round trip is deep-equal for every record kind under JSON-normalized numeric equivalence (including stringified 64-bit seeds and RNG state) | `ADR-0011`, `ADR-0002`, `ADR-0012`, `ADR-0016` ✅ |
| `TR-save-002` | Hybrid SAVE_VERSION = 3 with exact-integer version validation, retired v2 refusal, fail-closed w_meta compatibility gates (map_version, provinces_version, world_data_version), and additive idempotent field migrations | `ADR-0011`, `ADR-0012`, `ADR-0016` ✅ |
| `TR-config-001` | All runtime reads of assets/data/*.json pass through DataRegistry/GameData with fail-fast startup envelope validation (schema_version >= 1), recursive post-order freeze at session handoff, and pure-JSON atomic data.bin worker snapshots | `ADR-0012`, `ADR-0016` ✅ |
| `TR-sim-001` | Everything is deterministic from the seed: the same seed and actions give the same life | `ADR-0002`, `ADR-0001`, `ADR-0006`, `ADR-0011`, `ADR-0012`, `ADR-0013`, `ADR-0016` ✅ |
| `TR-ui-002` | One tooltip chain with delay, lock, close grace and depth 5; keyboard open, Tab wrap and Esc routing; accessibility timing settings | `ADR-0005`, `ADR-0016` ✅ |
| `TR-session-001` | Frontends reach the world only through GameSession; reads are copies that never write; a frontend runs at most one action or job at a time, off the main thread | `ADR-0006`, `ADR-0016` ✅ |

## Owned Scenario Warnings

None directly owned in `W1–W10`.

## Definition of Done

- [x] **Pre-Code Gate Cleared:** `ADR-0016` (`docs/architecture/adr-0016-the-way-94-way-graph-loader.md`, `390e7b6d9`) is `Accepted`, closing `TR-dao-001`, and `docs/architecture/control-manifest.md` is updated (`2026-12-02`; flagged for morning user review) — **Done**
- [x] Every story (`story-001` through `story-004`) implemented, reviewed and closed with `/story-done` (`9eea5aa42`, `1b0f82686`, `127e3c6ba`, `ae49508fb`)
- [x] **12 flagship Ways** (Sword pilot + 1 per 5 base elements + 6 variant/utility/capstone archetypes; `>= 6` open Ways) pass `dao.json` schema validation, **Locked Ruling A1** (`dao_node_cost = 2`, `dao_premium = 1.0` exact W/pt parity), and 94-Way `< 15 ms` / `<= 4 MB` stress checks
- [x] Automated GdUnit4 unit/integration tests and Python `test_engine.py` / `parity_export.py --check --quick` pass for Way selection, shared-point unlocks, `StatSheet` Phase 8 aggregation, Way capstones in single C++17 `FightCore`, `RatingService.build_sig(p)`, Core Formation+ NPC assignment, and `SAVE_VERSION = 3` save/load round-trips
- [x] `DaoDoScreen` 3rd `D1` `The Way` tab and `WayGlimpseModal` verified via run-and-observe (`25/25` cases PASS across `ui_the_way_test.gd`, `ui_frontend_rule_test.gd`, `ui_no_builtin_tooltips_test.gd`, `ui_dao_do_test.gd`; `lint_strings.py` `0` violations) with 4 visually inspected retained screenshots in `production/qa/evidence/` (`the-way-tab-{1280x720,1920x1080}.png`, `the-way-glimpse-modal-{1280x720,1920x1080}.png`)
