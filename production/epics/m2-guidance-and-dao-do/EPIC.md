# Epic: Guidance Layer & Đạo Đồ Polish (Tầng Chỉ Dẫn & Đạo Đồ)

> **Milestone**: M2 (Progression, NPC Builds, Achievements & Guidance)
> **Layer**: Feature *(Guidance read facade at Application/Presentation boundary + `#10` Feature Đạo Đồ)*
> **GDD**: `design/gdd/guidance-layer.md` (`#35`, Approved 2026-11-29), `design/gdd/dao-do.md` (`#10`, Cross-Review Waived 2026-11-29)
> **UX Spec**: Updates to `design/ux/abode-screen.md`, `design/ux/fight-preparation.md`, `design/ux/game-menu.md`, and `design/ux/hud.md` *(to be updated & approved via `/ux-design` + `/ux-review` in M2)*
> **Architecture Module**: Guidance Read Facade & Đạo Đồ (`src/gameplay/session/advisor.gd`, `state_snapshot.gd`, `game_query.gd`, `src/gameplay/events/event_resolver.gd`, `src/gameplay/dao_do/`, `src/ui/screens/dao_do_screen.gd`, `src/ui/hud/`)
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-12-01`)
> **Status**: Done
> **Stories**: 7 stories (`7 Done`, `0 Ready`, `0 Blocked`)

## Stories

| # | Story | Type | Status | ADR |
|---|-------|------|--------|-----|
| 001 | [Guidance Phase B1 Baseline Fixes, ADR-0006 Purity, Cache Hardening & Unified Lifespan Thresholds](story-001-phase-b1-baseline-fixes-purity-and-lifespan-thresholds.md) | Logic | Done | ADR-0006, ADR-0002, ADR-0001, ADR-0013 |
| 002 | [Full Realms Plant Plan, Atomic `apply_plant_plan()` (`W2`) & Stepped `retreat_until_ripe()`](story-002-plant-plan-apply-action-w2-and-retreat-until-ripe.md) | Integration | Done | ADR-0006, ADR-0002, ADR-0013, ADR-0014 |
| 003 | [Q4a Foreseen vs. Ambush/Blind Fight Odds (`W6`) & Q4b Dual Combat Formation Diagram Presets](story-003-q4-combat-odds-w6-and-dual-diagram-presets.md) | Integration | Done | ADR-0001, ADR-0002, ADR-0003, ADR-0006, ADR-0011 |
| 004 | [Structured Alerts Schema, Modern System Migrations, Extended `StateSnapshot`, Focus Previews & Onboarding Engine](story-004-structured-alerts-modern-migrations-focus-and-onboarding.md) | Logic | Done | ADR-0006, ADR-0007, ADR-0002, ADR-0003, ADR-0011, ADR-0013 |
| 005 | [Guidance Layer UI Surfaces (HUD Z1a Alerts, Z5 Escalation, Plant Plan, Fight Prep `W6`, Onboarding Hints) & Desktop Tooltip Gate (`ADR-0005`)](story-005-guidance-ui-hud-alerts-plant-plan-fight-prep-and-tooltip-gate.md) | UI | Done | ADR-0005, ADR-0006, ADR-0007, ADR-0013 |
| 006 | [`#10` Đạo Đồ — 4 Pending Out-of-Fight Tree Effects & Burning Lifespan Host Hook](story-006-dao-do-out-of-fight-tree-effects.md) | Integration | Done | ADR-0004, ADR-0001, ADR-0002, ADR-0012, ADR-0013, ADR-0014 |
| 007 | [`#10` Đạo Đồ Dedicated Side-Tree Tab (Cultivation Technique & Item Mini-Trees) & `DaoDoScreen` Polish](story-007-dao-do-side-tree-tab-and-screen-polish.md) | UI | Done | ADR-0004, ADR-0005, ADR-0006, ADR-0011, ADR-0013 |

## Overview

Delivers **Phases B1–B4** of *Guidance Layer (`#35`)* alongside the remaining **`#10` Đạo Đồ & Combat UI polish** (the separate **Side-Tree tab** for cultivation techniques & items and the **4 pending out-of-fight Đạo Đồ Effects**). Across `#35`, resolves all `9` baseline defects (`GL-B01..GL-B09`, including the `game_query.gd:185` event-card crash, remaining `GameQuery -> TerminalViews` isolation, deep-copy purity, and unified `0.10`/`0.03` lifespan thresholds), adds non-serialized `GameSession.state_revision` & bounded ephemeral `_read_cache` (zero `static var` caches on `Advisor`/`GameQuery`), and ships: (1) the full Realms `#8` **Plant Plan** (`B_remaining`, staggered multi-plot schedule, `seed_rarity_by_realm` and open-home-market gates, manual downgrade warnings, and atomic `GameSession.apply_plant_plan()` registered in `time-and-turn.md` Rules 2 & 3 — **`W2`**); (2) **Q4a** Foreseen `24`-trial off-thread fight odds vs. Ambush/Blind `#44` qualitative rating bands (`Overwhelming / Favored / Even / Risky / Deadly`), extending `EventResolver.fight_odds(..., opts)` and displaying a non-spoiler qualitative caution chip on Ambush/Blind previews when an enemy carries a known *Phù Bảo* or `talisman_pouch` (**`W6`**), while retiring `CombatPower.duel`; (3) **Q4b** dual Foreseen vs. Ambush/Blind combat formation diagram presets on `Character`; (4) modern `#16`/`#18`/`#19`/`#20`/`#47` Advisor alerts and extended flicker-free `StateSnapshot.diff()`; and (5) deterministic Focus Previews & Risk Bands, `2`-season Z5 `Check focus` escalation, `retreat_until_ripe()`, Z1a top-`4` alert cap, and Q3b Paradox/PoE contextual onboarding hints persisted in `PlayerSettings` (`new_player_hints` ON Life 1, OFF Life 2+, no forced tutorial or rigged roots).

Also closes the desktop visual & tooltip verification gate (`ADR-0005`: visible-window release-export tooltip demo at `1280×720` and `1920×1080`) alongside the `#10` Side-Tree tab and 4 out-of-fight Đạo Đồ Effects (`effects.md`, `dao-do.md`).

### Explicit Non-Goals / Phase D Deferrals
- **Multi-locale `.po` translation catalogs** stay in **M3** (`m3-localization`; M2 emits structured localizable alert/delta keys ready for M3).
- **`#39` The Way Guidance marginal-gain hooks** activate once scoped `#39` lands in **M3** (`m3-the-way-alpha`); M2 adds only safe no-op/stub wiring where `#39` data is absent.
- **Full NVDA/Narrator + Vietnamese IME desktop QA pass** completes in **M3** (`m3-localization`), while M2 validates visible-window tooltip geometry at `1280×720` and `1920×1080`.

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|------------------|-------------|
| `ADR-0001: Combat Engine in Godot` | Foreseen 24-trial fight previews compile through headless `CombatService` with zero UI/WorldDB mutation; retired `CombatPower.duel` fallback is deleted; 4 out-of-fight tree Effects obey shared JSON Effect validation. | HIGH |
| `ADR-0002: Random Streams` | All `Advisor`, `StateSnapshot`, and `GameQuery` reads leave `session.rng.state` bitwise identical; Foreseen 24-trial previews draw exclusively from keyed deterministic seeds. | LOW |
| `ADR-0003: Fight-Based Power Ratings` | Ambush/Blind previews peek stored `#44` ratings in `O(1)` (`RatingService.peek_person`) without mutating ratings or spawning main-thread fights. | MEDIUM |
| `ADR-0004: Đạo Đồ from the Drawn Map` | Keeps the frozen v5 map (`assets/data/dao_do_map.json`, 8,051 nodes / 7,289 Dao marks), implements the 4 remaining out-of-fight tree Effects, and places cultivation-technique/item mini-trees in their dedicated Side-Tree tab. | LOW |
| `ADR-0005: Tooltip Layer` | Validates `TooltipLayer` + `TooltipChain` (delay, lock, close grace, depth 5, `EscRouter`, AccessKit) in visible-window release export at `1280×720` and `1920×1080` across Focus Previews, Plant Plan, Fight Preparation, and Side-Tree tooltips. | HIGH |
| `ADR-0006: GameSession Facade & Frontend Rule` | Enforces 100% read-only purity on `Advisor`/`StateSnapshot`/`GameQuery` (deep copies, zero `TerminalViews`/`WorldDB` leakage, zero `static var` caches, ephemeral `GameSession._read_cache` keyed by `state_revision`), runs Foreseen 24-trial previews off-thread via `BackgroundCall`, and exposes `apply_plant_plan()` / `retreat_until_ripe()` as `GameSession` actions/jobs. | MEDIUM |
| `ADR-0007: Frontend's Own Block in Save Files` | Stores `focus_baselines`, `once_per_bottleneck`, and `once_per_lifespan` stop flags strictly in `#37`'s validated 4-key `"frontend"` save block (cleared on Continue-mode succession). | LOW |
| `ADR-0011: Save Format & WorldDB Persistence` | Persists dual Foreseen/Ambush formation diagram presets on `Character` under `SAVE_VERSION = 3` additive defaults while excluding ephemeral `state_revision`/`_read_cache` from `to_dict()`. | MEDIUM |
| `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract` | Builds `StatSheet`/`Breakdown` once per refresh (never per hover frame) and routes structured `Breakdown.to_dict().steps` to Guidance previews. | LOW |
| `ADR-0014: World Scale, Tick Order & Simulation Budget` | Preserves stepped multi-season Formula I rating budgets on `retreat_until_ripe()` and keeps `WorldTicker.tick()` unaffected by Guidance reads. | MEDIUM |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| `TR-session-001` | Frontends reach the world only through GameSession; reads are copies that never write; a frontend runs at most one action or job at a time, off the main thread | `ADR-0006` ✅ |
| `TR-dao-002` | The 8,051-node (7,289 Dao marks) Dao Do tree loads from the frozen v5 drawn map file, with its tree Effects run in both engines | `ADR-0004` ✅ |
| `TR-meridian-001` | NPC allocation takes at most 50 ms at 566 points and 5 ms at 120 | `ADR-0014`, `ADR-0004` ✅ |
| `TR-effects-001` | Effects are validated JSON records | `ADR-0001`, `ADR-0012` ✅ |
| `TR-combat-001` | Combat uses no clock, no engine nodes and no global state; it runs headless | `ADR-0001` ✅ |
| `TR-combat-002` | One full fight resolves under 50 ms in a headless export build | `ADR-0001` ✅ |
| `TR-sim-001` | Everything is deterministic from the seed: the same seed and actions give the same life | `ADR-0002`, `ADR-0001`, `ADR-0006`, `ADR-0011`, `ADR-0013`, `ADR-0014` ✅ |
| `TR-ui-002` | One tooltip chain with delay, lock, close grace and depth 5; keyboard open, Tab wrap and Esc routing; accessibility timing settings | `ADR-0005` ✅ |
| `TR-save-004` | Crash-safe Windows backup-swap (.tmp to .swap to target) slot persistence with 64 MiB read cap, <= 25 MiB snapshot and <= 2.0 s p95 off-main-thread save/load, rolling autosave, slot deletion, and validated 4-key frontend block | `ADR-0011`, `ADR-0007`, `ADR-0006` ✅ |

## Owned Scenario Warnings

| Warning | Owner | Resolution & Verification Hook |
|---------|-------|--------------------------------|
| **W2** | `gameplay-programmer` (+ `ux-designer`) | Add `seed_rarity_by_realm` and open-home-market checks to `Advisor.plant_plan()`, and register `GameSession.apply_plant_plan()` in `time-and-turn.md` Rules 2 & 3 with atomic pre-validation before mutating plots. Verified via GdUnit4 unit & integration tests. |
| **W6** | `gameplay-programmer` & `ui-programmer` | Extend `EventResolver.fight_odds(..., opts)` to accept optional `prep_offense_id`, `prep_defense_id`, and `phu_bao_armed: bool`, and display a non-spoiler qualitative caution chip on Ambush/Blind previews when an enemy carries a known *Phù Bảo* or `talisman_pouch`. Verified via unit test + retained UI screenshot. |

## Definition of Done

- Every story implemented, reviewed and closed with `/story-done`
- Updated UX specs (`abode-screen.md`, `fight-preparation.md`, `game-menu.md`, `hud.md`) `APPROVED` under `/ux-review`
- All `GL-B01..GL-B09` fixes, Q3–Q4 features, `W2` & `W6` hooks, and the 4 pending out-of-fight Đạo Đồ Effects verified via passing GdUnit4 tests (`session_reads_test.gd` proves bitwise-identical `to_dict()`/`rng.state` across all `#35` reads) and `#33` `autoplay.gd` compatibility checks
- Visible-window release-export tooltip demo (`ADR-0005`) verified at `1280×720` and `1920×1080`
- Fight Preparation (Foreseen vs. Ambush/Blind caution chip), Spirit Field Plant Plan, Z1a top-4 alerts, and `#10` Side-Tree tab verified via run-and-observe with retained screenshots in `production/qa/evidence/`
