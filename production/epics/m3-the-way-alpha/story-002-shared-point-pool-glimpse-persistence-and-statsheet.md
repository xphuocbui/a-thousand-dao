# Story 002: Shared Skill-Point Pool, Deterministic Glimpse, `SAVE_VERSION = 3` Persistence, `StatSheet` Phase 8 & `Advisor` Hooks

> **Epic**: The Way — Scoped Alpha Subset (Đạo)
> **Status**: Done
> **Layer**: Core
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/dao.md` (Core Rules 3–9, States & Transitions, Edge Cases, Formulas D1–D2, UI Requirements; `AC-DAO-04`–`09`, `AC-DAO-13`, `AC-DAO-14`, `AC-DAO-17`, `AC-DAO-18`, `AC-DAO-19`, `AC-DAO-24`), `design/gdd/guidance-layer.md` (migrated `#39` Advisor hints)
**UX Spec**: `design/ux/dao-do-view.md` (shared `D1 Points` pool & pending-blocker contract)
**Requirement**: `TR-dao-001`, `TR-stats-001`, `TR-modifiers-001`, `TR-save-001`, `TR-save-002`, `TR-session-001`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0016: The Way 94-Way Graph Loader, Shared-Pool Persistence & Combat/UI Contract`, `ADR-0002: Random Streams`, `ADR-0004: Đạo Đồ from the Drawn Map`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: Adds additive `SAVE_VERSION = 3` Way fields on `Character` and `GameSession` with idempotent data-removal refund reconciliation (`ADR-0011`), unifies `#10` Đạo Đồ / Side-Trees / `#39` The Way under one shared skill-point pool at `dao_node_cost = 2` (`ADR-0004`, Locked Ruling A1), wires deterministic keyed-RNG `dao_glimpse` offers (`"dao_offer:<seed>:<cid>:<realm>"`, `3` offered, pick `1`, max `4`/life) through Event Engine & `GameSession` (`way_pick_glimpse`, `way_apply`), exposes pure-peek deep-copied `GameQuery.dao_ways(s)` (`ADR-0006`), injects Way modifiers in `StatSheet.build()` Phase 8 under `KIND_WAY` (`< 0.5 ms`, `O(1)` empty fast-exit, structured `Breakdown` `"The Way: <way> — <node>"`, `ADR-0013`), and wires `#39` Advisor hints.
**ADR Version**: `ADR-0016`: `2026-12-02`; `ADR-0002`: `2026-11-29`; `ADR-0004`: `2026-11-19`; `ADR-0006`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0013`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Ensure `GameQuery.dao_ways(s)` deep-copies pure JSON containers via `duplicate(true)` (verified clean on 4.7.1 Probe #1) and never mutates `session.to_dict()` or `session.rng.state`. Validate `pending_way_glimpse.realm` using `DataRegistry.is_json_int()` pre-mutation during `GameSession.load_dict()` (`ADR-0011`, `ADR-0012`).

**Control Manifest Rules (this layer)**:
- Required: Keep `SAVE_VERSION = 3` with strictly additive fields (`ways_unlocked`, `way_nodes_open`, `way_glimpses_used`, `pending_way_glimpse`) and cast integer node IDs back to `int` in `Character.from_dict()` (`TR-save-001`); seed Way glimpse offers with `RngUtils.stable_hash("dao_offer:%s:%s:%d" % [game_seed_str, c.id, c.realm_index])` (`0` `session.rng` draws, never `stable_hash % N`); enforce `unspent = points_total - open_dao_marks - side_tree_points_spent - way_points_spent` in `SideTree.shared_point_budget()`; inject Way stat lines in `StatSheet` Phase 8 under `KIND_WAY` with `O(1)` empty fast-exit and `"The Way: <way> — <node>"` attribution; mark `GameSession.way_pick_glimpse` and `GameSession.way_apply` as `## Action.` (`ADR-0006`).
- Forbidden: Never bump `SAVE_VERSION` to `4`; never call global RNG or `stable_hash % N`; never allow player respec of bought Way nodes; never route Way breakthrough stat lines through `KIND_TREE` (they must count under `other_breakthrough()` / `10 pp` q-extras ceiling, `AC-DAO-18`); never cache a mutable `StatSheet` or mutate state inside `GameQuery.dao_ways()` / `Advisor`.
- Guardrail: `StatSheet.build()` `< 0.5 ms` (`O(1)` fast-exit with `0` allocations when `c.way_nodes_open.is_empty()`, `< 0.05 ms` overhead when 4 Ways are active); `SAVE_VERSION = 3` round-trip strictly JSON-normalized deep-equal.

---

## Acceptance Criteria

*From GDD `design/gdd/dao.md` (`AC-DAO-04`–`09`, `13`, `14`, `17`, `18`, `19`, `23`, `24`) and `ADR-0016` Decisions 2–5:*

- [x] **Additive `SAVE_VERSION = 3` Persistence & Idempotent Data-Removal Refunds (`TR-save-001`, `TR-save-002`, `AC-DAO-13`, `19`, `24`)**: `Character` persists `ways_unlocked: Array`, `way_nodes_open: Dictionary` (`way_id -> Array[int]`), and `way_glimpses_used: Dictionary` (`str(realm_index) -> true`), and `GameSession` persists + pre-mutation validates `pending_way_glimpse: Dictionary` additively under `SAVE_VERSION = 3` (legacy v3 saves without Way fields load cleanly with empty defaults; round-trips are JSON-normalized deep-equal). `DaoWay.reconcile_character(c, gd)` refunds `dao_node_cost` (`2` pts) into `c.tree_points` for any removed node or deleted Way on load without revoking surviving bought nodes or emitting duplicate capstone WorldDB events when new nodes are added to a Mastered Way.
- [x] **Shared Skill-Point Pool, Deterministic Keyed `dao_glimpse`, Event Engine & `GameSession` Actions (`TR-sim-001`, `TR-session-001`, `AC-DAO-04`–`08`, `14`, `17`, `23`)**:
  - `SideTree.shared_point_budget()` computes `way_points_spent = DaoWay.points_spent_total(c, gd)` so `#10` Đạo Đồ, Side-Trees, and `#39` The Way share `Character.tree_points` (`350` pts minus a `298`-pt Mastered Dao leaves exactly `52` pts for Đạo Đồ; `53rd` Dao mark refused, `AC-DAO-08`).
  - `EventValidator` and `EventResolver` support player-only effect `"dao_glimpse"`: refuses below Foundation Establishment (`r < 1`) or if this realm's allowance is already used (`AC-DAO-05`), skips without consuming allowance when `|E| == 0` (`AC-DAO-17`), checks root/technique requirements at `dao_req_purity_min = 30` once at glimpse (`AC-DAO-06`), and performs exact `k = min(dao_offer_size, |E|)` Fisher–Yates draws from keyed `RngUtils.stable_hash("dao_offer:...")` (`AC-DAO-04`).
  - `GameSession.pending_blocker()` surfaces `"way_glimpse"` right after `"perk_pick"`; `GameSession.way_pick_glimpse(way_id)` (`## Action.`) opens the chosen Way with `start_id = 0` free and writes one WorldDB event (`AC-DAO-14`), or declines on `""` consuming the realm's allowance while leaving offered Ways in `E` (`AC-DAO-17`).
  - `GameSession.way_apply(way_id, node_ids)` (`## Action.`, `_guard_mutating()`) validates all-or-nothing adjacency, flat `2 pts/node` cost with exact shortfall message, intra-/cross-Way capstone rival exclusion, and shared-`minor` deduplication (`AC-DAO-07`, `23`), writes **one** WorldDB event per capstone bought (and zero for completing the last non-capstone node, `AC-DAO-14`), triggers `_sync_and_rate()`, and bumps `state_revision`.
- [x] **`StatSheet` Phase 8 (`KIND_WAY`), Pure-Peek `GameQuery.dao_ways()` & `Advisor` `#39` Hooks (`TR-stats-001`, `TR-modifiers-001`, `TR-session-001`, `AC-DAO-09`, `15`, `18`)**:
  - `StatSheet` adds `const KIND_WAY := "way"` and calls `DaoWay.add_mods_to_sheet()` (plus numeric/combat fast-path equivalents) in Phase 8 of `build()`, `build_numeric()`, and `_build_combat_pre_item_into()` with `O(1)` fast-exit when `c.way_nodes_open.is_empty()`, exact integer-grid quantization, scoped-line routing (`scoped_lines()`), and structured `Breakdown` attribution `"The Way: <way> — <node>"`. Way `breakthrough_chance` lines enter `other_breakthrough()` under the `10 pp` q-extras ceiling (not `tree_breakthrough_k`, `AC-DAO-18`), and curved stats (`herb_growth_pct`, `alchemy_success`, `lifespan`) pass through Character Stats' curves (`AC-DAO-09`).
  - `GameQuery.dao_ways(s)` returns a pure-peek deep copy (`duplicate(true)`) containing glimpsed Ways, derived states (`glimpsed`/`keystoned`/`mastered`), shared point budget, node buyability/shortfalls, rival/shared-minor lock reasons, marginal gains on curved stats, and `pending_way_glimpse` (leaving `s.to_dict()` and `s.rng.state` bitwise identical).
  - `Advisor` emits `#39` guidance: `dao_glimpse_unused` heads-up from Foundation Establishment while the realm's glimpse is unused (showing unspent points and noting `110–170` nodes / `20` pts to first capstone; absent once used, `AC-DAO-15`), pre-buy marginal-gain preview on curved stats, and duplicate shared-minor dead-end markers.

---

## Implementation Notes

*Derived from `ADR-0016` Decisions 2–4 & 5, `ADR-0006`, `ADR-0011`, and `ADR-0013`:*

- Mirror `pending_perk_offer` / `pick_perk` in `src/gameplay/session/game_session.gd` for `pending_way_glimpse` / `way_pick_glimpse` so `_guard()`, `pending_blocker()`, `to_dict()`, `load_dict()` pre-mutation state-tuple validation, and `new_game()` / succession resets stay 100% consistent.
- Add at least one authored Foundation Establishment+ breakthrough/insight event template (or trigger hook in `assets/data/events_*.json` or Event Engine) carrying `"dao_glimpse"` so normal play reaches Way glimpses without cheats, while keeping `--dao` / test helpers clean for deterministic automated testing.
- In `StatSheet.build()`, add `DaoWay.add_mods_to_sheet(c, gd, sheet)` and static `"lines"` of held Way Effects in Phase 8 (after Phase 7 worn items / before `sheet._building = false`), verifying `StatSheet.build()` stays `< 0.5 ms` and `CombatPower.controlled()` remains acyclic (verify no Way stat line introduces a Phase 7 cycle). Wait: `than_thuc_pct` on `Kiếm Đạo` (`Sword Heart` facet) raises `than_thuc` which `CombatPower.controlled()` reads in Phase 7! To preserve Phase 7 acyclicity (`ADR-0013`: everything that raises `than_thuc` runs before Phase 7 `CombatPower.controlled()`), run Way plain stat lines alongside Đạo Đồ/Side-Trees (or extract `than_thuc_pct` / run Way plain lines before Phase 7 and Way Effect post-pass `sheet_from` lines in Phase 8) — verify in unit test that `Kiếm Đạo`'s `than_thuc_pct` cleanly increases `CombatPower.controlled()` artifact control! Document that exact ordering in `stat_sheet.gd` comments so Phase 8 `sheet_from` and Way stat lines are 100% acyclic.
- Update `GameQuery.dao_do(s)` and `GameQuery.side_trees(s)` shared budget dict so all three tabs report identical `way_points_spent` and `unspent`.

---

## Out of Scope

*Handled by neighbouring stories or later milestones — do not implement here:*

- Story 003: Registering Way combat Effects in `assets/data/combat_effects.json`, `FighterCompiler` combat compilation, `RatingService.build_sig(p)`, and Core Formation+ NPC Way assignment.
- Story 004: `DaoDoScreen` `D1` Tab 3 (`WayGraphView`), `WayGlimpseModal`, and windowed visual verification.

---

## Files

*Expected code and test files:*

- `src/gameplay/dao/dao_way.gd` (extend with eligibility, keyed glimpse offer, allocation validation/apply, derived state, WorldDB events, load reconciliation, and `StatSheet` modifier collection)
- `src/gameplay/dao_do/side_tree.gd` (wire `way_points_spent` into `shared_point_budget()`)
- `src/gameplay/character/character.gd` (additive `SAVE_VERSION = 3` fields `ways_unlocked`, `way_nodes_open`, `way_glimpses_used` + `to_dict`/`from_dict`)
- `src/gameplay/character/stat_sheet.gd` (`KIND_WAY` + Way modifiers & Phase 8 post-pass in `build`, `build_numeric`, `_build_combat_pre_item_into`)
- `src/gameplay/events/event_validator.gd` & `src/gameplay/events/event_resolver.gd` (`dao_glimpse` player-only effect validation & resolution)
- `src/gameplay/session/game_session.gd` (`pending_way_glimpse`, `pending_blocker`, `way_pick_glimpse`, `way_apply`, `to_dict`/`load_dict` validation + reconciliation)
- `src/gameplay/session/game_query.gd` (`dao_ways(s)` pure-peek deep copy + shared budget sync in `dao_do`/`side_trees`)
- `src/gameplay/session/advisor.gd` (`dao_glimpse_unused`, marginal-gain curve preview, duplicate shared-minor dead-end markers)
- `assets/data/events_cultivation.json` (new — `schema_version: 1`, authored FE+ `"ev_dao_glimpse_insight"` event template carrying `"dao_glimpse"`)
- `tests/integration/dao/dao_way_session_test.gd` (new — comprehensive GdUnit4 integration suite covering `AC-DAO-04`–`09`, `13`, `14`, `15`, `17`, `18`, `19`, `23`, `24` & pure-peek / `SAVE_VERSION = 3` round-trips)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Deterministic keyed `dao_glimpse`, per-realm allowance & Event Engine rules (`AC-DAO-04`, `05`, `06`, `17`)
  - Setup: Run Qi Refining (`r=0`), Foundation Establishment (`r=1`), and higher-realm characters with varying Fire purity (`29` vs `30`), `|E| = 7`, `|E| = 2`, and `|E| = 0`
  - Verify: Qi Refining gets no glimpse; Foundation Establishment gets `1` glimpse and a 2nd in the same realm is refused; unused allowance does not carry to Core Formation; Fire Way offered at purity `30` and excluded at `29`; `|E| = 7` returns `3` distinct Ways identically for same seed with `0` `session.rng` shift; `|E| = 2` returns `2`; `|E| = 0` skips and keeps allowance; declining consumes allowance and keeps offered Ways in `E`; unlocked Way persists after technique change
  - Pass condition: All glimpse assertions pass deterministically across repeated seeded runs.
- **AC-2**: Shared skill-point pool, adjacency, rivals, shared minors, WorldDB events & `SAVE_VERSION = 3` reconciliation (`AC-DAO-07`, `08`, `13`, `14`, `19`, `23`, `24`)
  - Setup: Give a character `350` points, glimpse a `298`-pt Way, buy nodes through to capstones, attempt rival capstones & duplicate shared minors, save/load, and simulate data-removal/data-addition fixtures
  - Verify: Mastering `149` buyable nodes leaves `52` pts in Đạo Đồ and refuses the `53rd` Dao mark; unglimpsed/disconnected/shortfall/rival/duplicate-shared-minor buys refuse cleanly with zero point deduction; each capstone purchase emits exactly `1` WorldDB event (and final non-capstone emits `0`); save/load round-trips deep-equally under `SAVE_VERSION = 3`; removed node/Way refunds `2` pts per bought node while keeping surviving nodes; added node demotes Mastered to Keystoned with no duplicate event
  - Pass condition: All shared-pool, WorldDB, and save/migration tests pass with `0` errors.
- **AC-3**: `StatSheet` Phase 8 (`KIND_WAY`), q-extras clamping, pure-peek `GameQuery` & `Advisor` (`AC-DAO-09`, `15`, `18`)
  - Setup: Build `StatSheet` with Đạo Đồ `breakthrough_chance` (`8 pp` / `5.5 pp`) + Way `4 pp` line, Way `herb_growth_pct` line, and `Kiếm Đạo` `than_thuc_pct`; inspect `GameQuery.dao_ways(s)` and `Advisor` before and after glimpse
  - Verify: `8 + 4` clamps at `10 pp` with clamp line while `5.5 + 4 = 9.5 pp` is unclamped; `herb_growth_pct` passes through curve without clamp line; `Breakdown` attributes `"The Way: <way> — <node>"`; `StatSheet.build()` stays `< 0.5 ms` with `0`-alloc fast-exit when empty; `GameQuery.dao_ways(s)` leaves `to_dict()` and `rng.state` bitwise identical; `Advisor` shows `dao_glimpse_unused` at `r >= 1` until used, marginal-gain previews, and duplicate shared-minor dead-end markers
  - Pass condition: All `StatSheet`, `GameQuery`, `Advisor`, and existing `save_load_hardening_test.gd` suites pass.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Automated GdUnit4 integration & regression suites (verified `2026-12-02`):
  - `python -I tools/run-tests-balanced.py --jobs 4 tests/integration/dao/dao_way_session_test.gd tests/unit/dao/dao_way_loader_test.gd tests/unit/session/save_load_hardening_test.gd tests/integration/dao_do/dao_do_side_trees_test.gd tests/unit/session/guidance_alerts_and_snapshot_test.gd`
  - Result: **PASS — 30 cases across 5 units in 2 buckets, 0 errors, 0 failures, 0 orphans, exit code 0** (`wall 183.0s`).
- Parse check on all modified/created `.gd` files clean

**Status**: [x] Verified

---

## Dependencies

- Depends on: `production/epics/m3-the-way-alpha/story-001-dao-graph-schema-loader-and-12-flagship-ways.md`
- Unlocks: `production/epics/m3-the-way-alpha/story-003-way-combat-effects-capstones-rating-and-npc-assignment.md`
