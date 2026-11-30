# Epic: Artifact Refining (Luyện Chế Pháp Bảo)

> **Milestone**: M1 (Craft & Economy Redesigns + Locked Ruling A3 Sinks)
> **Layer**: Feature
> **GDD**: `design/gdd/artifact-refining.md` (`#16`, Approved 2026-11-29)
> **UX Spec**: `design/ux/refining-window.md` (Approved 2026-11-30)
> **Architecture Module**: Crafts — Artifact Refining (`src/gameplay/crafting/`, `src/gameplay/world/map_works.gd`, `src/ui/windows/refining_window.*`, cross-window touchpoints)
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-11-29`)
> **Status**: In Progress
> **Stories**: 8 stories (7 Done, 1 Ready, 0 Blocked)

## Overview

Replaces the early Artifact Refining stub with the full five-operation *Khí Đạo* (`luyen_khi`) crafting system across all 22 artifact bases and five realm tiers: **Custom Forging** (Unbound Tradeable vs. `bound: true` Personal Soul-Imprint, structural-only `V_cat = 0` materials with two-stage minimal-overshoot knapsack auto-fill, Metal primary / Fire secondary affinity, variant-element convergence, material-driven affix biasing gated at `>= 25%` share, Formula I structural `origin_market` inheritance, and universal `grade_cap` / `forge_scarred` / Khí vận crits), **Repeatable Named-Item Forging** from discovered `artifact_blueprint` items across the 131 non-unique craftable templates, safe Bind-on-Reforge **Tier Raising** (*thăng giai*) both personally and via **Master Refiner Commissions** at seats with an `artifact_forge` (enforcing `W4` embargo/closed/hostile-sect refusal gates), **Affix Tempering** (*tôi luyện*, Mode A re-roll / Mode B elevate grade), and uncapped **Natal Treasure Nourishing** (*ôn dưỡng bản mệnh pháp bảo*) via `_pass_season` Step 9b with `W4` Cap `#3` `+1` extra slot strictly keyed on `c.natal_item_id != ""`.

Integrates the Cave Abode `earth_fire_furnace` (*Địa Hỏa Lò*) home work under two-step `CaveAbode.eff_level` pre-guards, routes all crafting fuel and commission burns cleanly through `MoneyLedger.player_pay(..., "burn_craft")` to preserve Formula H `|gap| == 0`, and delivers the approved two-column `RefiningWindow` workbench (plus `InventoryWindow`, `CharacterWindow`, `MarketWindow`, and `AbodeScreen` touchpoints) strictly through `ADR-0006` pure-peek reads and `BackgroundCall` off-thread execution.

### Explicit Non-Goals / Phase D Deferrals
- **NPC lazy Natal Treasure nourishment (`natal_base_seasons` / `natal_anchor_season`, `BuildGenerator.sync_natal_pause()`)** belongs strictly to **M2** (`m2-npc-builds`).
- **`#35` Guidance Layer refining/Natal Advisor alerts** belong to **M2** (`m2-guidance-and-dao-do`).
- **Full `.po` / Tier-2 overlay localization** belongs to **M3** (`m3-localization`); M1 UI uses clean semantic string boundaries ready for M3 extraction.
- **Audio cues** belong to **M3** (`m3-audio-integration`).

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|------------------|-------------|
| `ADR-0002: Random Streams` | All refining success, grade, affix, and crit draws consume the explicit passed `session.rng` (zero global RNG); sampling tests use fixed seed lists. | LOW |
| `ADR-0005: Tooltip Layer` | `RefiningWindow` probability, grade-bar, fuel, and affix tooltips register via `TooltipLayer.set_tip()` and render structured `Breakdown.to_dict().steps` with `EscRouter` & AccessKit support (zero built-in tooltips). | HIGH |
| `ADR-0006: GameSession Facade & Frontend Rule` | All 1-season refining operations and 0-season `learn_blueprint` execute as `GameSession` actions off-thread via `BackgroundCall`; live previews read strictly through pure-peek `GameQuery` deep copies with zero UI mutation. | MEDIUM |
| `ADR-0008: Provinces as World Records` | Reads `artifact_forge` seat bonuses (`refining_success +3/lvl`) from `StatSheet` without double-counting and gates Master Refiner Commissions on province/seat building presence. | LOW |
| `ADR-0011: Save Format & WorldDB Persistence` | Persists `natal_item_id`, `artifact_blueprint` items, `bound`, `origin_market`, and additive `SAVE_VERSION = 3` fields (including legacy `nurtured_id` migration) with deep-equal JSON round-trips. | MEDIUM |
| `ADR-0012: Data-Driven Config & Worker Snapshot Contract` | Loads `crafting_refining.json`, `items_artifacts.json`, `items_named.json`, and `map_works.json` strictly through frozen `DataRegistry`/`GameData` (zero direct `FileAccess` reads in `src/`). | MEDIUM |
| `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract` | Routes `refining_success`, `refine_grade_chance`, Natal attack/defense scaling, and Cap `#3` `+1` extra slot cleanly through ephemeral `StatSheet.build()` and `Breakdown`. | LOW |
| `ADR-0014: World Scale, Tick Order & Simulation Budget` | Executes player Natal nourishment strictly at `S0` `_pass_season` Step 9b without instantiating `StatSheet` inside `WorldTicker.tick()`. | MEDIUM |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| `TR-sim-001` | Everything is deterministic from the seed: the same seed and actions give the same life | `ADR-0002`, `ADR-0006`, `ADR-0011`, `ADR-0012`, `ADR-0013`, `ADR-0014` ✅ |
| `TR-modifiers-001` | Every stat total comes from one provider interface that returns a Breakdown | `ADR-0013` ✅ |
| `TR-stats-001` | Character Stats' provider interface is the single stability point (about 20 dependents) | `ADR-0013` ✅ |
| `TR-config-001` | All runtime reads of assets/data/*.json pass through DataRegistry/GameData with fail-fast startup envelope validation (schema_version >= 1), recursive post-order freeze at session handoff, and pure-JSON atomic data.bin worker snapshots | `ADR-0012` ✅ |
| `TR-save-001` | A save/load round trip is deep-equal for every record kind under JSON-normalized numeric equivalence (including stringified 64-bit seeds and RNG state) | `ADR-0011`, `ADR-0002`, `ADR-0012` ✅ |
| `TR-save-002` | Hybrid SAVE_VERSION = 3 with exact-integer version validation, retired v2 refusal, fail-closed w_meta compatibility gates (map_version, provinces_version, world_data_version), and additive idempotent field migrations | `ADR-0011`, `ADR-0008`, `ADR-0012` ✅ |
| `TR-world-003` | The season runs in one fixed order, S0 session rollover and WorldTicker steps S1 to S11 (preserving ADR-0008 one-season province lag), with every callee named | `ADR-0014`, `ADR-0008` ✅ |
| `TR-session-001` | Frontends reach the world only through GameSession; reads are copies that never write; a frontend runs at most one action or job at a time, off the main thread | `ADR-0006` ✅ |
| `TR-ui-002` | One tooltip chain with delay, lock, close grace and depth 5; keyboard open, Tab wrap and Esc routing; accessibility timing settings | `ADR-0005` ✅ |

## Owned Scenario Warnings

| Warning | Owner | Resolution & Verification Hook |
|---------|-------|--------------------------------|
| **W4** | `economy-designer` & `gameplay-programmer` | Enforce `market.md:47` embargo/closed/hostile-sect (`st <= -30`) refusal gates on Master Refiner Commission (`artifact-refining.md:82`), and key Cap `#3` `+1` extra slot strictly on `c.natal_item_id != ""` (never `not c.natal_paused`). Verified via dedicated GdUnit4 unit tests. |

## Stories

| # | Story | Type | Status | ADR |
|---|-------|------|--------|-----|
| 001 | [Refining Data Schema, R2–R4 Materials & Earth-Fire Furnace Config](story-001-refining-data-schema-and-furnace-config.md) | Config/Data | Done | ADR-0012, ADR-0008 |
| 002 | [Success Odds, Asymptotic Fuel, Furnace Pre-Guards & Knapsack Picker](story-002-success-fuel-furnace-and-knapsack.md) | Logic | Done | ADR-0013, ADR-0008, ADR-0012 |
| 003 | [Custom Forging Grade Rolls, Affix Bias, `forge_scarred` & Named Blueprints](story-003-custom-grade-affix-and-named-blueprints.md) | Logic | Done | ADR-0002, ADR-0013, ADR-0011 |
| 004 | [Tier Raising, Master Commissions (W4), Affix Tempering & Anti-Arbitrage](story-004-tier-raising-commissions-and-tempering.md) | Logic | Done | ADR-0002, ADR-0008, ADR-0013 |
| 005 | [Natal Treasure Attunement, Slot Priority, Step 9b Nourishment & Cap `#3` (W4)](story-005-natal-bond-step9b-and-cap3.md) | Logic | Done | ADR-0013, ADR-0014 |
| 006 | [Session Actions, `GameQuery` Facade, `MoneyLedger` Conservation & `SAVE_VERSION = 3` Persistence](story-006-session-economy-and-save-integration.md) | Integration | Done | ADR-0006, ADR-0011, ADR-0014, ADR-0002 |
| 007 | [`RefiningWindow` Workbench UI & Cross-Window Touchpoints](story-007-refining-window-and-cross-window-ui.md) | UI | Done | ADR-0005, ADR-0006, ADR-0013, ADR-0010 |
| 008 | [Art Bible Visual Polish, `#0B0D10` Element Chips, Colourblind & Reduced-Motion Verification](story-008-art-bible-visual-and-accessibility-polish.md) | Visual/Feel | Ready | ADR-0005, ADR-0010 |

## Definition of Done

- Every story implemented, reviewed and closed with `/story-done`
- All `20/20` acceptance criteria of `design/gdd/artifact-refining.md` verified via passing GdUnit4 unit & integration tests in `tests/unit/` and `tests/integration/`
- `W4` unit tests pass for embargo/closed/hostile-sect commission refusals and Cap `#3` `c.natal_item_id != ""` keying
- `MoneyLedger` conservation property test confirms `burn_craft` and commission flows hold Formula H `|gap| == 0`
- `SAVE_VERSION = 3` save/load round-trip test passes for forged, tiered, tempered, blueprint, and Natal items
- `RefiningWindow` and cross-window touchpoints verified via run-and-observe with retained screenshots in `production/qa/evidence/` (`ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd` passing)
