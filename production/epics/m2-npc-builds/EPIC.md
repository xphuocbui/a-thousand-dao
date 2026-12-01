# Epic: NPC Build Generation & Cast Ratings Regeneration

> **Milestone**: M2 (Progression, NPC Builds, Achievements & Guidance)
> **Layer**: Feature
> **GDD**: `design/gdd/npc-builds.md` (`#24`, Approved 2026-11-29)
> **UX Spec**: None *(headless build assembly & lifecycle evolution; surfaced read-only on existing `CharacterWindow` & `RankingsWindow`)*
> **Architecture Module**: NPC Build Generation & World Assembly (`src/gameplay/build/`, `src/gameplay/world/`, `src/gameplay/combat/fight/fighter_compiler.gd`, `src/gameplay/combat/ranking/`, `tools/design/combat_sim/`)
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-12-01`)
> **Status**: Ready
> **Stories**: 6 stories (0 Done, 6 Ready, 0 Blocked)

## Overview

Delivers **Phases B1–B4** of *NPC Build Generation (`#24`)* and executes the final offline regeneration of **`assets/data/cast_ratings.json`** (`1,769 / 1,769` hits, `AC-PR-58`) once M1 craft/economy schemas are locked. Under **Phase B1**, enforces `_allocate_tree` before `_equip_build` across `BuildGenerator.create_person` and `CastBuilds.make`, deterministically backfills all `1,312` Tier-C empty-`thien_phu` records (`cast_tp:<key>`), aligns `rich_family_upbringings` and isolated `<seed>:cast_fate:<key>` streams, fixes Đạo Đồ allocator defects (Chaos focus, `purity_mult`, step cap, `npc: false`, Cap `#16/#17` exclusivity), implements dynamic `on_stage_up` and `on_breakthrough` selective in-place write-back (preserving float `linh_thach`, held-gear set-completion equip per `#13` OQ `#30`, uncapped Rule 11 runtime slots per `#13` OQ `#26`, and `bound: true` baseline manuals), routes `WorldTicker` duel checks (`defeated_by_lesser`, `duel_kill_p`) through `#44` `RatingService` F7, retires legacy `c.traits` writes/consumers, and externalizes all 5 hardcoded `build_generator.gd` constants into `world_generation.json`.

Under **Phase B2**, adds zero-write two-field lazy Natal Treasure nourishment (`natal_base_seasons`, `natal_anchor_season`, `BuildGenerator.sync_natal_pause()` on S8/S8b/S9/`try_equip_acquired`, quantized `build_sig`) for Core Formation+ NPCs, expands `_train_skills()` to all 6 craft skills (`dan_dao`, `linh_thuc`, `tran_phap`, `luyen_khi`, `phu_luc`, `ngu_thu`) plus `16/16` authored beast-owner `ngu_thu` backfill, fixes `scripture_pavilion` worldgen ordering and pre-stub S4 `_intake` admission ordering, wires `sects.md` Rule 20b `lineage`/`tree_route`, and enforces QR 2-piece set 1-worn/2nd-held rules. Under **Phase B3**, ships unified `BuildGenerator.try_equip_acquired` (`#20` Rule 11 surplus-swap, `#30` Rule 9 & Rule 18 bans) and **Author Ruling A1 Option A** standalone `c.is_beast` `FighterCompiler` parity across GDScript and Python. Under **Phase B4**, ships flag-gated `#17` `person.diagram` (`<= 25%` `diagram_share_max` census gate), `#18` `talisman_pouch` (real fights only, zero random *Phù Bảo*), `#19` bounded procedural companions (`80` beasts / `40` colonies, `npc_companions_enabled`), and regenerates `cast_ratings.json`.

### Explicit Non-Goals / Phase D Deferrals
- **Multi-fighter combat for the 31 parked world-depth records (`design/world/depth/builds/postponed-2026-11-26.json`)** stays deferred to **Phase D**.
- **NPC `#39` The Way (*Đạo*) assignment** waits until scoped `#39` lands in **M3** (`m3-the-way-alpha`).
- **Localization overlays for NPC names/bios** belong to **M3** (`m3-localization`).

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|------------------|-------------|
| `ADR-0001: Combat Engine in Godot` | Option A standalone `c.is_beast` compilation and Phase B4 combat loadouts maintain strict GDScript/Python dual-engine parity without mutating `WorldDB` or cached `FighterProfile`s. | HIGH |
| `ADR-0002: Random Streams` | Uses isolated person-keyed `cast_tp:<key>` (zero `game_seed` drift) and `<seed>:cast_fate:<key>` streams via `RngUtils.stable_hash()`; never calls global RNG. | LOW |
| `ADR-0003: Fight-Based Power Ratings` | `RatingService` is the sole combat power authority for world duels (`F7`), pre-bakes lazy Natal on main thread before `RatingWorkerPool` dispatch, and validates regenerated `cast_ratings.json` (`1,769/1,769` hits). | MEDIUM |
| `ADR-0004: Đạo Đồ from the Drawn Map` | Allocates NPCs strictly on the frozen v5 map (`assets/data/dao_do_map.json`) before gear equipping so tree slots and Capabilities `#2`/`#3`/`#16`/`#17` are live. | LOW |
| `ADR-0008: Provinces as World Records` | Moves `Provinces.build` → `MapProduction` → `Provinces.season` → `ProvinceBuildings` chain before `_step_random_fill` so `scripture_pavilion` halls are active at worldgen. | LOW |
| `ADR-0009: The World-Depth Export` | Preserves all `1,909` authored cast (`1,748` living) and `21` authored beasts from `world_history.json` without hand-editing exported data. | LOW |
| `ADR-0011: Save Format & WorldDB Persistence` | Persists `natal_base_seasons`, `natal_anchor_season`, `natal_paused`, `diagram`, `talisman_pouch`, and bounded companion fields cleanly under `SAVE_VERSION = 3` additive defaults. | MEDIUM |
| `ADR-0012: Data-Driven Config & Worker Snapshot Contract` | Externalizes all 5 `build_generator.gd` constants into `world_generation.json` and reads all catalogues strictly through frozen `DataRegistry`/`GameData`. | MEDIUM |
| `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract` | Compiles NPCs through ephemeral `StatSheet.build()` (never cached on `Character`) and respects `Ladder` realm/stage bounds without hardcoded counts. | LOW |
| `ADR-0014: World Scale, Tick Order & Simulation Budget` | Enforces deterministic `BuildGenerator.allocate()` (`tree_alloc_max_pops = 2000`; `tree_alloc_budget_ms <= 0.0` in cast/CI/replays), pre-stub S4 intake, zero-write lazy Natal, `80/40` companion caps, and `WorldTicker <= 150 ms` mean / `<= 250 ms` p99. | MEDIUM |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| `TR-sim-001` | Everything is deterministic from the seed: the same seed and actions give the same life | `ADR-0002`, `ADR-0001`, `ADR-0011`, `ADR-0012`, `ADR-0013`, `ADR-0014` ✅ |
| `TR-combat-001` | Combat uses no clock, no engine nodes and no global state; it runs headless | `ADR-0001` ✅ |
| `TR-combat-003` | NPC-against-NPC world fights are decided from fight-based ratings (the power number); the closed-form rating profile stays only for rating_clash in wars | `ADR-0003`, `ADR-0014` ✅ |
| `TR-meridian-001` | NPC allocation takes at most 50 ms at 566 points and 5 ms at 120 | `ADR-0014`, `ADR-0004` ✅ |
| `TR-power-001` | A season batch runs at most 10,000 fights off the main thread with no main-thread frame over 33 ms; the player's synchronous panel completes within 200 ms (AC-PR-51) | `ADR-0003`, `ADR-0014` ✅ |
| `TR-power-002` | World fights are deterministic: keyed seeds and one session draw per world fight (rule 13) | `ADR-0002`, `ADR-0003`, `ADR-0014` ✅ |
| `TR-world-001` | At least 5,000 living cultivators (world_cultivators_min = 5,000; hard invariant never under 3,000); per-province and per-region work runs once a season | `ADR-0014`, `ADR-0008` ✅ |
| `TR-world-002` | World tick mean at most 150 ms and p99 at most 250 ms at 5,000 cultivators (AC-LW-26, provisional) | `ADR-0014` ✅ |
| `TR-world-003` | The season runs in one fixed order, S0 session rollover and WorldTicker steps S1 to S11 (preserving ADR-0008 one-season province lag), with every callee named | `ADR-0014`, `ADR-0008` ✅ |
| `TR-items-001` | About 200,000 items at 5,000 cultivators | `ADR-0014`, `ADR-0011` ✅ |
| `TR-stats-001` | Character Stats' provider interface is the single stability point (about 20 dependents) | `ADR-0013` ✅ |
| `TR-realms-001` | The realm ladder is a data contract owned by Realms | `ADR-0013`, `ADR-0012` ✅ |
| `TR-config-001` | All runtime reads of assets/data/*.json pass through DataRegistry/GameData with fail-fast startup envelope validation (schema_version >= 1), recursive post-order freeze at session handoff, and pure-JSON atomic data.bin worker snapshots | `ADR-0012` ✅ |

## Owned Scenario Warnings

None directly owned in `W1–W10` *(consumes M1 `W4` Cap `#3` `c.natal_item_id != ""` semantics inside `sync_natal_pause()`, and supplies `#18` `talisman_pouch` loadouts read by M2 `W6`)*.

## Definition of Done

- Every story implemented, reviewed and closed with `/story-done`
- All `AC-NB-01..24` acceptance criteria of `design/gdd/npc-builds.md` verified via passing GdUnit4 unit/integration tests and Python combat parity tests (including Option A standalone `c.is_beast` compilation)
- **`export_cast_ratings.gd --check` passes `1,769 / 1,769` hits (`AC-PR-58`)** after regenerating `assets/data/cast_ratings.json` on final M1+M2 schemas
- Balance Harness census confirms `#17` `diagram_share_max <= 0.25`, bounded `80/40` procedural companions, and `#44` anchor/clipping health
- Release-export `WorldTicker.tick()` remains `<= 150 ms` mean / `<= 250 ms` p99 with `sync_natal_pause()`, dynamic stage-up/breakthrough, and bounded companions enabled

## Stories

| # | Story | Type | Status | ADR |
|---|-------|------|--------|-----|
| 001 | [Phase B1 Pipeline Reordering, Cast Fidelity, Đạo Đồ Allocator Fixes & Config Externalization](story-001-phase-b1-pipeline-cast-fidelity-and-allocator.md) | Logic | Ready | ADR-0002, ADR-0004, ADR-0009, ADR-0012, ADR-0013, ADR-0014 |
| 002 | [Phase B1 Dynamic Stage-Up/Breakthrough Progression, Uncapped Runtime Slots & Rating-Backed World Duels](story-002-phase-b1-dynamic-progression-and-rating-duels.md) | Integration | Ready | ADR-0003, ADR-0014, ADR-0002, ADR-0011, ADR-0013 |
| 003 | [Phase B2 Zero-Write Lazy Natal Nourishment, 6-Skill Craft Mastery, Worldgen/Intake Ordering & Sect Lineage](story-003-phase-b2-lazy-natal-six-skills-and-worldgen-wiring.md) | Integration | Ready | ADR-0014, ADR-0008, ADR-0003, ADR-0011, ADR-0009, ADR-0012, ADR-0013 |
| 004 | [Phase B3 Unified NPC Equip/Surplus-Swap Contract & Option A Standalone Spirit Beast Compilation](story-004-phase-b3-unified-equip-swap-and-beast-compilation.md) | Integration | Ready | ADR-0001, ADR-0003, ADR-0012, ADR-0013, ADR-0014 |
| 005 | [Phase B4 Flag-Gated Combat Formation Diagrams, Real-Fight Talisman Pouches & Bounded Procedural Companions](story-005-phase-b4-diagrams-talisman-pouches-and-bounded-companions.md) | Integration | Ready | ADR-0001, ADR-0002, ADR-0003, ADR-0011, ADR-0012, ADR-0014 |
| 006 | [Phase B4/C Selective Cast Digest, Census Gates, cast_ratings.json Regeneration & Simulation Budgets](story-006-cast-ratings-regeneration-census-and-perf-gate.md) | Integration | Ready | ADR-0003, ADR-0014, ADR-0002, ADR-0009, ADR-0012 |
