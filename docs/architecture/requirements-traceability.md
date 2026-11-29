# Architecture Traceability Index
Last Updated: 2026-11-29
Engine: Godot 4.7 (4.7.1 installed — `4.7.1.stable.official.a13da4feb`)
Source: `docs/architecture/architecture-review-2026-11-29.md` (full review, `workflow: standard`, **CONCERNS — 0 blocking issues**)

> Contract-level traceability matrix across all **47 system GDDs** (`52` top-level `.md` files in `design/gdd/`), **14 Accepted ADRs** (`ADR-0001` through `ADR-0014`), and **34 registered TRs** in `docs/architecture/tr-registry.yaml` (`32` active, `2` deprecated for parked `#29` LLM Game Master). No `production/epics/` exists yet; Phase 3b RTM story/test columns will be added when `/architecture-review rtm` runs in Production.

## Coverage Summary
- **Total requirements:** 34 (`32` active, `2` parked/deprecated)
- **Covered (Accepted ADR):** **30** (`88.2%` of total; **`93.8%` of 32 active**; **`100%` of Foundation, Core, Application, and Presentation critical requirements**)
- **Covered by a Proposed ADR:** **0** *(all 14 ADRs are `Accepted`)*
- **Partial:** **1** (`TR-travel-001`, Feature layer — non-blocking at `workflow: standard`)
- **Gaps:** **1** (`TR-dao-001`, Feature layer, deferred to Milestone 3 `Alpha` — non-blocking at `workflow: standard`)
- **Parked (LLM, deprecated in registry):** **2** (`TR-llm-001`, `TR-llm-002`)

*(Delta vs. 2026-11-22 FAIL baseline: `9 → 30` Covered, `2 → 0` Proposed, `5 → 1` Partial, `12 → 1` Gaps, `30 → 34` total TRs; all 4 prior Blocking Issues closed.)*

## Full Matrix

| Requirement ID | GDD | Layer | Requirement | ADR Coverage | Status |
|---|---|---|---|---|---|
| TR-sim-001 | `design/gdd/combat.md` *(+ `deterministic-sim-core.md`)* | Foundation / Core | Same seed and actions give the same life | ADR-0002, ADR-0001, ADR-0006, ADR-0011, ADR-0012, ADR-0013, ADR-0014 | ✅ |
| TR-sim-002 | `design/gdd/effects.md` *(+ `deterministic-sim-core.md`)* | Foundation / Core | Counted chance consumes no random draw; sampling tests use fixed seed lists | ADR-0002 (D6) | ✅ |
| TR-save-001 | `design/gdd/canh-gioi.md` *(+ `save-load.md`)* | Foundation | Save/load round trip is deep-equal for every record kind under JSON-normalized numeric equivalence (revised 2026-11-29) | ADR-0011 (D4.3), ADR-0002, ADR-0007, ADR-0012 | ✅ |
| TR-save-002 | `design/gdd/item-database.md` *(+ `save-load.md`)* | Foundation | Hybrid `SAVE_VERSION = 3`, exact-int version check, retired v2 refusal, fail-closed `w_meta` gates, additive migrations (revised 2026-11-29) | ADR-0011 (D3), ADR-0008 (D10), ADR-0009 (D9), ADR-0012 (D3–D4) | ✅ |
| TR-save-003 | `design/gdd/travel-map.md` *(+ `save-load.md`, `world-database.md`)* | Foundation | Full 20/21-table `WorldDB` snapshot with `game_seed` and `w_meta`; static continent, province shapes, catalogues, and history stay in `assets/data` (revised 2026-11-29) | ADR-0011 (D4), ADR-0008, ADR-0009 | ✅ |
| TR-combat-001 | `design/gdd/combat.md` | Core / Feature | Combat uses no clock, no engine nodes, and no global state; runs headless | ADR-0001 | ✅ |
| TR-combat-002 | `design/gdd/combat.md` | Core / Feature | One full fight resolves under 50 ms in a headless export build | ADR-0001 | ✅ |
| TR-combat-003 | `design/gdd/combat.md` *(+ `power-rankings.md`)* | Feature | NPC-vs-NPC world fights decided from fight-based ratings; closed-form `rating_clash` stays only for wars (revised 2026-11-22) | ADR-0003, ADR-0014 | ✅ |
| TR-effects-001 | `design/gdd/effects.md` *(+ `data-driven-config.md`)* | Core / Foundation | Effects are validated JSON records | ADR-0001, ADR-0012 (D3) | ✅ |
| TR-modifiers-001 | `design/gdd/modifiers.md` | Core | Every stat total comes from one provider interface that returns a `Breakdown` | ADR-0013 (D1–D2), ADR-0001 | ✅ |
| TR-items-001 | `design/gdd/item-database.md` | Foundation / Feature | About 200,000 items at 5,000 cultivators | ADR-0014 (D1), ADR-0011 (D4) | ✅ |
| TR-world-001 | `design/gdd/canh-gioi.md` *(+ `world-database.md`, `provinces.md`)* | Foundation / Feature | At least 5,000 living cultivators (`world_cultivators_min = 5,000`; never `< 3,000`); per-province and per-region work once a season (revised 2026-11-29) | ADR-0014 (D1, D2b), ADR-0008 | ✅ |
| TR-meridian-001 | `design/gdd/dao-do.md` *(+ `npc-builds.md`)* | Feature | NPC allocation at most 50 ms at 566 points and 5 ms at 120 | ADR-0014 (D3), ADR-0004 | ✅ |
| TR-dao-001 | `design/gdd/dao.md` | Feature *(M3 Alpha)* | 94 Ways, each a graph of about 150 nodes | none *(explicitly deferred to Milestone 3 `Alpha`)* | ❌ GAP |
| TR-travel-001 | `design/gdd/travel-map.md` *(+ `provinces.md`, `world-generation.md`)* | Feature | One authored tile continent built from index images and stored by a build tool | ADR-0008 (provinces), ADR-0009 (world-depth), ADR-0011 (`map_version`/bitset) — continent index-image build pipeline & `TravelGrid` routing lack a dedicated ADR | ⚠️ Partial |
| TR-quests-001 | `design/gdd/quests.md` *(+ `localization.md`)* | Feature / Presentation | Authored template quest with slots; brief stored in save and not regenerated (re-rendered in active locale without mutating slots) | ADR-0002 (D5), ADR-0010 (D1.2), ADR-0011 (D4) | ✅ |
| TR-llm-001 | `design/gdd/game-concept.md` | Presentation | LLM acts inside engine budgets; template fallback always works | none | ➖ Parked (deprecated) |
| TR-llm-002 | `design/gdd/game-concept.md` | Presentation | Structured-output reliability; no UI blocking during an LLM call | none | ➖ Parked (deprecated) |
| TR-ui-001 | `design/gdd/game-concept.md` *(+ `localization.md`)* | Presentation | 2D UI in Vietnamese, Chinese and English, with accessibility | ADR-0010, ADR-0005, ADR-0006, ADR-0007 | ✅ |
| TR-realms-001 | `design/gdd/canh-gioi.md` | Core | Realm ladder is a data contract owned by Realms (`cultivation_realms.json` + `Ladder`) | ADR-0013 (D4), ADR-0012 | ✅ |
| TR-stats-001 | `design/gdd/character-stats.md` | Core | Character Stats' provider interface (`StatSheet`) is the single stability point (~20 dependents) | ADR-0013 (D1–D3) | ✅ |
| TR-session-001 | `design/ux/hud.md` *(+ `guidance-layer.md`, `time-and-turn.md`, `debug-terminal.md`)* | Application / Presentation | Frontends reach world only through `GameSession` & Guidance copies; reads never write; at most one action/job off main thread | ADR-0006 | ✅ |
| TR-ui-002 | `design/ux/hud.md` | Presentation | One tooltip chain (delay, lock, close grace, depth 5), keyboard/Tab/Esc routing, accessibility timing settings | ADR-0005 | ✅ |
| TR-power-001 | `design/gdd/power-rankings.md` | Feature | Season batch `<= 10,000` fights off main thread (`<= 33 ms` main-thread frames); player sync panel `<= 200 ms` (`AC-PR-51`) | ADR-0003 (D13, D13a), ADR-0014 (D4) | ✅ |
| TR-power-002 | `design/gdd/power-rankings.md` | Feature | World fights deterministic: keyed seeds and one session draw per world fight | ADR-0002 (D4), ADR-0003 (D4), ADR-0014 (D4) | ✅ |
| TR-dao-002 | `design/gdd/dao-do.md` | Feature | 8,051-node (7,289 Dao marks) Đạo Đồ tree loads from frozen v5 drawn map file; tree Effects run in both engines (revised 2026-11-29) | ADR-0004 | ✅ |
| TR-world-002 | `design/gdd/living-world-tick.md` | Foundation / Feature | World tick mean `<= 150 ms` and p99 `<= 250 ms` at 5,000 cultivators (`AC-LW-26`, provisional; M0 Track 2 profiling gate from `~459 ms`) | ADR-0014 (D3) | ✅ |
| TR-world-003 | `design/gdd/living-world-tick.md` *(+ `time-and-turn.md`)* | Foundation / Feature | One fixed season order: `S0` session rollover and `WorldTicker` `S1–S11` (preserving `ADR-0008` one-season province lag), every callee named (revised 2026-11-29) | ADR-0014 (D2a–D2b), ADR-0008 (D4) | ✅ |
| TR-world-004 | `design/gdd/living-world-tick.md` *(+ `provinces.md`, `npc-relationships.md`)* | Foundation / Feature | Callee budgets: sects `<= 8/15 ms`, ties S8b `<= 7 ms` p95, map `<= 20/50 ms`, provinces `<= 5 ms` (`AC-PV-24`) (revised 2026-11-29) | ADR-0014 (D3), ADR-0008 | ✅ |
| TR-codex-001 | `design/gdd/codex-karmic-carryover.md` | Foundation | Codex lives on player profile (`user://codex.json`) outside any save; only counters live in save | ADR-0011 (D5) | ✅ |
| TR-config-001 | `design/gdd/data-driven-config.md` *(new 2026-11-29)* | Foundation | Single-reader `DataRegistry`/`GameData`, fail-fast `schema_version >= 1` envelope, recursive post-order `freeze()`, pure-JSON atomic `data.bin` | ADR-0012 | ✅ |
| TR-l10n-001 | `design/gdd/localization.md` *(new 2026-11-29)* | Presentation / Foundation | Two-tier `.po`/`.mo` (`TranslationDomain`, no `OptimizedTranslation`) + lazy `assets/data/l10n/` (`0`-byte `data.bin`), DI `Loc`/`LocaleFormat`, Foundation `TextNorm`, AccessKit/IME guards | ADR-0010, ADR-0012 (D1) | ✅ |
| TR-ach-001 | `design/gdd/achievements.md` *(new 2026-11-29)* | Foundation | Achievements persist on profile (`user://achievements.json`) outside saves with crash-safe `.swap` writes, `.corrupt.<ts>.bak` quarantine + startup notice, test-run isolation | ADR-0011 (D2, D5) | ✅ |
| TR-save-004 | `design/gdd/save-load.md` *(new 2026-11-29)* | Foundation / Presentation | Crash-safe Windows `.swap` slot writes, `64 MiB` read cap, `<= 25 MiB` / `<= 2.0 s` p95 off-thread save/load, rolling autosave, slot delete, validated 4-key `"frontend"` block | ADR-0011 (D1–D2, D6), ADR-0007, ADR-0006 (D6) | ✅ |

## Known Gaps (Non-Blocking under `workflow: standard`)

| ID | Layer | Status | Suggested ADR | Engine Risk | Milestone |
|---|---|---|---|---|---|
| `TR-dao-001` | Feature | ❌ GAP | `/architecture-decision the-way-94-way-graph-loader` (`#39` The Way: 94 Ways × ~150 nodes `dao.json` loader, UI, and save schema) | LOW | Deferred to Milestone 3 (`Alpha`) |
| `TR-travel-001` | Feature | ⚠️ Partial | `/architecture-decision fixed-world-continent-map-pipeline` *(optional unless map pipeline changes: continent index-image → `.bin`/qi build tool, painted terrain atlas, and `TravelGrid` `<= 50 ms` route query)* | LOW | Advisory (province records, world-depth export, and `map_version` already covered by `ADR-0008`/`0009`/`0011`) |

Zero Foundation, Core, Application, or Presentation requirements are uncovered, and zero ADRs remain `Proposed`.

## Superseded & Reworded Requirements
- **Deprecated (parked `#29` LLM Game Master, 2026-11-15):** `TR-llm-001`, `TR-llm-002`.
- **Reworded 2026-11-22 (IDs preserved):** `TR-combat-003` (`combat.md` amended for fight-based ratings), `TR-quests-001` (offline authored templates).
- **Reworded 2026-11-29 (IDs preserved):**
  - `TR-save-001`: clarified JSON-normalized numeric equivalence & stringified 64-bit seeds/RNG (`ADR-0011` D4.3).
  - `TR-save-002`: reconciled from `version > 3` bump to hybrid `SAVE_VERSION = 3` + exact-int check + v2 refusal + fail-closed `w_meta` + additive migrations (`ADR-0011` D3, `save-load.md` OQ #3, `item-database.md` `AC-ID-68`).
  - `TR-save-003`: reconciled from seed-plus-delta replay to full 20/21-table `WorldDB` snapshot + static data in `assets/data` (`ADR-0011` D4, `travel-map.md:511`, `world-database.md` OQ #7).
  - `TR-world-001`: synced floor to `world_cultivators_min = 5,000` (hard invariant never `< 3,000`) and per-province/per-region seasonal cadence (`ADR-0008`, `ADR-0014`).
  - `TR-dao-002`: synced node count from `8,057` to live `8,051` (`7,289` Dao marks) matching `dao-do.md`, `architecture.md`, and `assets/data/dao_do_map.json`.
  - `TR-world-003`: expanded `S1–S10` to `S0` session rollover + `WorldTicker` `S1–S11` with `ADR-0008` one-season province lag (`ADR-0014` D2).
  - `TR-world-004`: added `Provinces.season <= 5 ms` (`AC-PV-24`, `provinces.md`, `ADR-0008`, `ADR-0014`).
- **New TRs registered 2026-11-29 (appended at end):** `TR-config-001` (`#1`), `TR-l10n-001` (`#34`), `TR-ach-001` (`#32`), `TR-save-004` (`#5`).
