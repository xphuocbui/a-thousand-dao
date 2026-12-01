# Epic: Progression Edges (Thiên Mệnh & Cơ Duyên)

> **Milestone**: M2 (Progression, NPC Builds, Achievements & Guidance)
> **Layer**: Core
> **GDD**: `design/gdd/progression-edges.md` (`#11`, Approved 2026-11-29)
> **UX Spec**: `design/ux/birth-creation.md` *(to be authored & approved via `/ux-design` + `/ux-review` in M2)*
> **Architecture Module**: Core Rules Kernel — Progression Edges & StatSheet Unification (`src/gameplay/cultivation/progression_edges.gd`, `src/gameplay/character/stat_sheet.gd`, `src/gameplay/session/game_session.gd`, `src/gameplay/events/`, `src/gameplay/world/`)
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-12-01`)
> **Status**: Ready
> **Stories**: 6 stories (0 Done, 6 Ready, 0 Blocked)

## Overview

Delivers **Phases B1–B3** of *Progression Edges (`#11`)*, resolving all `7` surfaced baseline defects (`PE-B01..PE-B07`) and ratifying rulings **Q1–Q4** while strictly preserving calibrated macro breakthrough targets (`0.70 / 0.70 / 0.30 / 0.20` protagonist; `1/8, 1/12, 1/15, 1/20` NPC) and `gate_steps`. **Phase B1** introduces the reload-safe two-step birth and Continue-mode succession perk offer/commit flow (`pending_perk_offer`, `commit_perk()`, `pending_blocker()` `"perk_pick"` priority after `life_over` and before `event`/`mercy`), emits `perks`/`unheld_perks`/`total_perks` in succession views (`PE-B01..PE-B03`), unifies Part 4's protagonist `breakthrough_bonus_by_gate` inside `StatSheet.build()` Phase 2 with itemized per-source `KIND_PERK` `Breakdown` lines and Character Sheet *Fate & life* display, retires `talismans.gd`'s orphaned breakthrough check (`PE-B06`), and deep-copies `co_duyen_used` in `to_dict()`.

**Phase B2** overhauls offline Fortuitous Encounters (*cơ duyên*, 100% offline with `#29` LLM removed): charging `co_duyen_used[r]` strictly on gift grant with a `2`-season per-template cooldown and missing-herb eligibility gate, re-weighting bottleneck gifts (`45` pill / `40` missing herb / `15` talisman with `0.5×` held-talisman factor), adding the 4th `requires_edge` Deity Transformation insight template (`co_duyen_ngo_dao`), and wiring **Q1 three-channel `co_duyen_pct`** across bottleneck pulse frequency, Event Engine Formula B `[0.1, 10.0]` draw weights, and Travel & Map Formula F secret/clue discovery (`m_disc ∈ [1.0, 2.0]`, `p_detect_eff < 1.0`). **Phase B3** wires authored `p.fates` override before `npc_step_chance` (`PE-B05`), applies lightweight NPC perk `tho_nguyen` `+20%` lifespan in `WorldTicker` (`PE-B07`), passes `db` consistently to `npc_step_chance` (`PE-B04`), canonicalizes `rich_family_upbringings` and Cap `#6 = 0.03` (Q4), and delivers the `birth-creation.md` UX spec & UI polish.

### Explicit Non-Goals / Phase D Deferrals
- **Do NOT alter base breakthrough formulas (`canh-gioi.md` Formulas C/F) or `npc.gate_steps` (`balance-depth.md` macro targets stay strictly untouched).**
- **Low-priority optional balance polish** (Cross-Review Phase 3 Warnings #2–#5: `#47` Cave Abode grade-cost cliff, `#15` T2–T4 repeatable pills, `tán tu` niche, veteran `K_new`) is triaged only after M2 stratified `n_base = 1..5` census data is collected.
- **Full `.po` localization of perk/vignette copy** belongs to **M3** (`m3-localization`).

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|------------------|-------------|
| `ADR-0002: Random Streams` | All perk offers, *cơ duyên* pulses, and NPC fate rolls draw deterministically from explicit passed RNG streams (zero global RNG; counted-chance / zero-draw guards per `TR-sim-002`). | LOW |
| `ADR-0005: Tooltip Layer` | Birth perk cards, Breakthrough Preview itemized `KIND_PERK` lines, and *Fate & life* readouts render structured `Breakdown.to_dict().steps` via `TooltipLayer.set_tip()`. | HIGH |
| `ADR-0006: GameSession Facade & Frontend Rule` | Exposes `commit_perk()` as a `GameSession` action and `"perk_pick"` inside pure-peek `pending_blocker()` (`life_over -> perk_pick -> event -> mercy -> none`), with `TurnController.gate()` blocking turns while a perk pick is pending. | MEDIUM |
| `ADR-0011: Save Format & WorldDB Persistence` | Pre-mutation validates `(life_over, playthrough_status, playthrough_mode, player.alive, pending_perk_offer, pending_perk_context)` on load and deep-copies `co_duyen_used` under `SAVE_VERSION = 3`. | MEDIUM |
| `ADR-0012: Data-Driven Config & Worker Snapshot Contract` | Reads `character_edges.json` and `events_templates.json` strictly through frozen `DataRegistry`/`GameData` (externalizing `safe_failure_tam_ma_mult` and `plan_herb_age_search_cap`, deprecating dead keys). | MEDIUM |
| `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract` | Executes `ProgressionEdges.add_protagonist_mods` inside `StatSheet.build()` Phase 2, itemizes every `KIND_PERK` line in `CultivationRules.breakthrough_chance()`'s `Breakdown`, and guards all gate-indexed arrays against `Ladder`. | LOW |
| `ADR-0014: World Scale, Tick Order & Simulation Budget` | Applies lightweight NPC `tho_nguyen` lifespan and authored `p.fates` inside `WorldTicker.tick()` without instantiating `StatSheet` per NPC, keeping `<= 150 ms` mean / `<= 250 ms` p99. | MEDIUM |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| `TR-sim-001` | Everything is deterministic from the seed: the same seed and actions give the same life | `ADR-0002`, `ADR-0006`, `ADR-0011`, `ADR-0012`, `ADR-0013`, `ADR-0014` ✅ |
| `TR-sim-002` | A counted chance consumes no random draw; sampling tests use fixed seed lists | `ADR-0002` ✅ |
| `TR-stats-001` | Character Stats' provider interface is the single stability point (about 20 dependents) | `ADR-0013` ✅ |
| `TR-modifiers-001` | Every stat total comes from one provider interface that returns a Breakdown | `ADR-0013` ✅ |
| `TR-realms-001` | The realm ladder is a data contract owned by Realms | `ADR-0013`, `ADR-0012` ✅ |
| `TR-save-001` | A save/load round trip is deep-equal for every record kind under JSON-normalized numeric equivalence (including stringified 64-bit seeds and RNG state) | `ADR-0011`, `ADR-0002`, `ADR-0012` ✅ |
| `TR-save-002` | Hybrid SAVE_VERSION = 3 with exact-integer version validation, retired v2 refusal, fail-closed w_meta compatibility gates (map_version, provinces_version, world_data_version), and additive idempotent field migrations | `ADR-0011`, `ADR-0012` ✅ |
| `TR-session-001` | Frontends reach the world only through GameSession; reads are copies that never write; a frontend runs at most one action or job at a time, off the main thread | `ADR-0006` ✅ |
| `TR-config-001` | All runtime reads of assets/data/*.json pass through DataRegistry/GameData with fail-fast startup envelope validation (schema_version >= 1), recursive post-order freeze at session handoff, and pure-JSON atomic data.bin worker snapshots | `ADR-0012` ✅ |

## Owned Scenario Warnings

None directly owned in `W1–W10`.

## Stories

| # | Story | Type | Status | ADR |
|---|-------|------|--------|-----|
| 001 | [Edges Config Hygiene, Event Data Schemas & Bounds-Safe Helpers](story-001-edges-config-hygiene-and-data-schemas.md) | Config/Data | Ready | ADR-0012, ADR-0013 |
| 002 | [`StatSheet` Protagonist Unification, Itemized `KIND_PERK` Breakdown, Perk Curves & Talisman Cleanup](story-002-stat-sheet-unification-perk-curves-and-talisman-cleanup.md) | Logic | Ready | ADR-0013, ADR-0012, ADR-0011 |
| 003 | [Reload-Safe Two-Step Perk Offer/Commit, Succession Views & `GameQuery` Fate Contract](story-003-two-step-perk-offer-commit-and-succession-views.md) | Integration | Ready | ADR-0006, ADR-0011, ADR-0002 |
| 004 | [Offline *Cơ Duyên* Grant-Time Tracking, Event Conditions & Q1 Three-Channel `co_duyen_pct` Wiring](story-004-offline-co-duyen-grant-tracking-and-three-channel-wiring.md) | Logic | Ready | ADR-0002, ADR-0012, ADR-0013, ADR-0014 |
| 005 | [Authored Cast `p.fates`, NPC `tho_nguyen` Lifespan Parity, Consistent `db` Passing & Macro Sanity Check](story-005-npc-fates-lifespan-parity-db-consistency-and-macro-check.md) | Integration | Ready | ADR-0014, ADR-0002, ADR-0012 |
| 006 | [Birth & Succession Destiny Perk Picker UI, Character Sheet *Fate & life* Tab & Breakthrough Breakdown Polish](story-006-birth-succession-perk-picker-and-fate-sheet-ui.md) | UI | Ready | ADR-0005, ADR-0006, ADR-0013 |

## Definition of Done

- Every story implemented, reviewed and closed with `/story-done`
- `design/ux/birth-creation.md` authored and `APPROVED` under `/ux-review`
- All `PE-B01..PE-B07` fixes, Q1–Q4 mechanics, and acceptance criteria of `design/gdd/progression-edges.md` verified via passing GdUnit4 unit & integration tests (including reload-safe `pending_perk_offer` save/load round-trips)
- Balance Harness stratified `n_base = 1..5` `autoplay.gd` + `npc_cohort.gd` verification confirms macro breakthrough targets (`0.70 / 0.70 / 0.30 / 0.20` protagonist; `1/8, 1/12, 1/15, 1/20` NPC) remain intact
- Birth Creation & *Fate & life* UI screens verified via run-and-observe with retained screenshots in `production/qa/evidence/`
