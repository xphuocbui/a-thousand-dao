# Story 001: Guidance Phase B1 Baseline Fixes, ADR-0006 Purity, Cache Hardening & Unified Lifespan Thresholds

> **Epic**: Guidance Layer & Đạo Đồ Polish (Tầng Chỉ Dẫn & Đạo Đồ)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/guidance-layer.md` (Core Rules 1, 3, 4, 5, 7, 9, 11; Part A `GL-B01..GL-B09`; Formulas F4, F5, F6; `AC-GL-03` through `AC-GL-11`, `AC-GL-30`)
**Requirement**: `TR-session-001`, `TR-sim-001`, `TR-combat-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0002: Random Streams`, `ADR-0001: Combat Engine in Godot`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: All `#35` Guidance modules (`Advisor`, `StateSnapshot`, `GameQuery`) remain stateless `static func` read-only boundaries returning deep copies (`duplicate(true)`) with zero `TerminalViews`/`WorldDB` leakage and bounded ephemeral memoization strictly inside non-serialized `GameSession._read_cache` keyed by `state_revision` (`ADR-0006`), leaving `session.to_dict()` and `session.rng.state` bitwise identical (`ADR-0002`), retiring legacy `CombatPower.duel` fallback (`ADR-0001`), and reusing `StatSheet`/`Breakdown` once per refresh (`ADR-0013`).
**ADR Version**: `ADR-0006`: `2026-11-29`; `ADR-0002`: `2026-11-29`; `ADR-0001`: `2026-12-01`; `ADR-0013`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `Dictionary.duplicate(true)` and `Array.duplicate(true)` are empirically verified on Godot 4.7.1 for nested JSON deep copies (`godot-471-api-probes-2026-11-29.md` Probe #1); `ADR-0006` carries `MEDIUM` risk for `BackgroundCall` single-job thread safety, and `ADR-0001` requires explicit `return` statements on typed-return GDScript 4.7 overrides.

**Control Manifest Rules (this layer)**:
- Required: Keep every `Advisor`, `StateSnapshot`, and `GameQuery` function strictly read-only (`0` `WorldDB` writes, `0` `session.rng` draws, deep copies only, `0` `static var` caches); cap non-serialized `GameSession._read_cache` at `read_cache_max_entries = 128` and clear on `new_game()`, `load_dict()`, and every `state_revision` bump; enforce downward dependency isolation (`src/gameplay/` and `src/ui/` never reference `TerminalViews`, `TerminalIO`, or `TerminalApp`).
- Forbidden: Never return live `WorldDB` records (`db.get_record`); never call `CombatPower.duel` or `ratio_exponent` in `advisor.gd`/`game_query.gd`; never call Godot global RNG (`randi`/`randf`) or `RatingService.ensure()`/`refresh_person()` inside Guidance reads; never serialize `state_revision` or `_read_cache` into `GameSession.to_dict()`.
- Guardrail: Guidance pure-peek reads leave `session.to_dict()` and `session.rng.state` bitwise identical; `StatSheet.build()` `< 0.5 ms` per build; `read_cache_max_entries = 128` bounds ephemeral RAM across long harness runs.

---

## Acceptance Criteria

*From GDD `design/gdd/guidance-layer.md` (Phase B1 — `AC-GL-03` through `AC-GL-11`, `AC-GL-30`):*

- [x] **Unified Event Choice Preview, `CombatPower.duel` Retirement, Modal Precedence & Zero `TerminalViews` Coupling (`AC-GL-03`, `AC-GL-04`, `AC-GL-09`, `GL-B01`, `GL-B06`, `GL-B07`)**: `Advisor.event_choice_preview(s, ev, index, preset_override = {})` is the single shared helper called by both `Advisor.choice_odds(s, index)` and `GameQuery.pending_event(s)` — aligning `"stat"` check previews (`evade` stealth + non-consuming `Talismans.apply_for_check(..., false)`), guarding missing/empty/dead `enemy_id` (`{ok: false, mode: "unavailable", chance: -1.0}`), and removing all references to `CombatPower.duel` and `ratio_exponent` in `advisor.gd` and `game_query.gd` (`AC-CB-64`); `Advisor.alerts()` and `Advisor.actions()` enforce `GameSession._guard()` modal precedence (`life_over` Continue-mode `STATUS_SUCCESSION` commands `succession`/`heir`/`rebirth`/`end_playthrough` vs. One-Life `"new"` -> blocking `perk_pick` / `commit_perk` -> blocking `event` -> blocking `mercy` / `mercy spare` & `mercy kill` -> non-blocking `pending_tribulation_reward` `opportunity`/`goal`); and `ui_frontend_rule_test.gd` verifies zero references to `TerminalViews`, `TerminalIO`, `TerminalApp`, or `terminal_main` across both `src/gameplay/` and `src/ui/` while `GameQuery.dao_do(s).next_points` uses a pure gameplay helper.
- [x] **Herb Accounting, Away-From-Home Reserve Symmetry, Fuel Guard & Knowledge-Filtered `TravelGrid` Navigation (`AC-GL-05`, `AC-GL-06`, `AC-GL-07`, `AC-GL-08`, `GL-B02`, `GL-B03`, `GL-B04a–b`, `GL-B05`)**: `Advisor.ingredient_status()` preserves `have = int(have_e)` (never resetting to `0`), reserves held ripe main herbs exclusively for main-herb entries before companion pools, assigns multi-element herbs via per-instance greedy reservation (at most once per recipe), and away from home without Capability `#14` emits `command = ""`, `at_home_required = true`, and `seed_price` (preserving `#33` Formula 3 reserve while enabling remote `harvest`/`plant` under Cap `#14`); `_craft_goals()` checks both `find_ingredients(c, r).ok` and `c.linh_thach >= s.alchemy.fuel(r)`; `Advisor.herb_ground_for()` returns `best.duplicate(true)` (never a live `WorldDB` record); and `nearest_work_place()`, `next_hop()`, and `herb_ground_for()` filter strictly by `MapKnowledge.knows_place` and open `MapChange.realm_state` while routing via `TravelGrid` on continent worlds (keeping road BFS solely as off-continent test fallback).
- [x] **Unified Lifespan Thresholds, Unrated Power Guard & Bounded Ephemeral `_read_cache` (`AC-GL-10`, `AC-GL-11`, `AC-GL-30`, `GL-B08a–b`, `GL-B09a`)**: `assets/data/session_advisor.json` replaces fixed `lifespan_warning_years = 15` with `lifespan_warn_share = 0.10`, `lifespan_urgent_share = 0.03`, and `lifespan_urgent_years = 5.0` (matching `ui_hud.json:lifespan_warn_share`), consumed identically by `Advisor` and HUD Z1 Lifespan Box (with `L_cap = 0.0` guarded to `"urgent"` without divide-by-zero); `StateSnapshot.take(s)` includes `"name"` and `"player_name"` equal to `s.player.name`, and both `StateSnapshot.diff()` and `MapScreen._refresh_boxes()` guard unrated `a.power < 0 -> b.power >= 0` transitions by emitting neutral `"power_rated"` (`delta == 0`, empty HUD box delta, never `+(R + 1)`); and `GameSession._read_cache` enforces `read_cache_max_entries = 128` cap, remains excluded from `to_dict()`, clears on `new_game()`, `load_dict()`, and every `state_revision` increment, while `Advisor` and `GameQuery` hold zero `static var` mutable caches.

---

## Implementation Notes

*Derived from `ADR-0006`, `ADR-0002`, `ADR-0001`, and `ADR-0013` Implementation Guidelines:*

- Add a single helper `GameSession.cache_put(key: String, value: Variant) -> void` (or enforce `READ_CACHE_MAX_ENTRIES = 128` inside `game_session.gd`) that evicts/clears when `_read_cache.size() >= READ_CACHE_MAX_ENTRIES` so every caller (`Advisor`, `GameQuery`) inherits the same bounded ephemeral cache discipline without ever adding `static var` caches on stateless modules.
- Preserve 100% backward compatibility for existing public `Advisor` and `StateSnapshot` signatures consumed by `tools/balance/autoplay.gd` (`recipe_for_tag`, `ingredient_status`, `best_pill`, `next_plant`, `choice_odds`, `can_work_here`, `nearest_work_place`, `next_hop`) and `src/debug_terminal/` (`goals`, `actions`, `progress`, `breakthrough_odds`, `StateSnapshot.take`/`diff`).
- Keep `GameQuery` and `Advisor` free of any `Node`, scene, `TerminalViews`, `TerminalIO`, or `TerminalApp` reference; extend `tests/integration/ui/ui_frontend_rule_test.gd` to scan `src/gameplay/` in addition to `src/ui/` for `TerminalViews`/`TerminalIO`/`TerminalApp`/`terminal_main`.
- Verify `tests/unit/session/session_reads_test.gd` asserts bitwise-identical `session.to_dict()` and `session.rng.state` before and after every newly added or fixed read method.

---

## Out of Scope

*Handled by neighbouring stories or later milestones — do not implement here:*

- Story 002: Full Realms `#8` `Advisor.plant_plan()`, `evaluate_manual_sow`/`evaluate_manual_layout`, `GameSession.apply_plant_plan()` (`W2`), and stepped `retreat_until_ripe()`.
- Story 003: Q4a Foreseen `24`-trial off-thread `BackgroundCall` combat odds, Ambush/Blind `#44` qualitative rating bands (`W6`), and Q4b dual Foreseen/Ambush formation diagram presets.
- Story 004: Canonical 13-key structured alert schema, modern `#16`/`#18`/`#19`/`#20`/`#47`/`#22`/`#7`/`#21`/`#26` Advisor migrations, extended `StateSnapshot.diff(..., mode)`, Focus Previews, and contextual onboarding hints.
- Story 005: HUD Z1a alert row UI, Plant Plan panel UI, Fight Prep `W6` caution chip UI, and desktop tooltip demo.
- M3 (`m3-localization`): `.po` catalogs, `Loc`/`LocaleFormat` translation lookups, and `en_PSEUDO` layout testing.

---

## Files

*Planned code, data, and test files:*

- `assets/data/session_advisor.json`
- `src/gameplay/session/advisor.gd`
- `src/gameplay/session/game_query.gd`
- `src/gameplay/session/game_session.gd`
- `src/gameplay/session/state_snapshot.gd`
- `src/gameplay/dao_do/dao_do_tree.gd`
- `src/ui/greybox/map_screen.gd`
- `tests/unit/session/guidance_phase_b1_test.gd` (new)
- `tests/unit/session/session_reads_test.gd`
- `tests/integration/ui/ui_frontend_rule_test.gd`

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Unified event choice preview, `CombatPower.duel` deletion, modal precedence & `TerminalViews` isolation (`AC-GL-03`, `AC-GL-04`, `AC-GL-09`)
  - Given: A live `GameSession` with pending event fixtures (`"stat"` evade choice + evade talisman; `"combat"` choice with live NPC and with missing/dead `enemy_id`), plus modal fixtures for `STATUS_SUCCESSION`, One-Life `life_over`, `pending_perk_offer`, `has_pending_mercy()`, and non-blocking `pending_tribulation_reward`
  - When: Invoking `GameQuery.pending_event(s)`, `Advisor.choice_odds(s, i)`, `Advisor.alerts(s)`, `Advisor.actions(s)`, and running `ui_frontend_rule_test.gd`
  - Then: Both `pending_event` and `choice_odds` return identical values with zero crash (`{ok: false, mode: "unavailable", chance: -1.0}` on missing/dead enemy); zero occurrences of `CombatPower.duel`/`ratio_exponent` in `advisor.gd`/`game_query.gd`; modal actions obey strict precedence (`STATUS_SUCCESSION` never emits bare `"new"`, `mercy` emits `mercy spare`/`mercy kill`, `perk_pick` emits `commit_perk`, `pending_tribulation_reward` stays non-blocking); and `ui_frontend_rule_test.gd` reports zero `TerminalViews`/`TerminalIO`/`TerminalApp` hits in `src/gameplay/` and `src/ui/`.
  - Edge cases: `session == null` or `session.player == null` returns empty alerts/snapshot cleanly; `session.to_dict()` and `session.rng.state` remain bitwise identical.
- **AC-2**: Herb reservation, away-from-home symmetry, cauldron fuel guard & knowledge-filtered `TravelGrid` navigation (`AC-GL-05`, `AC-GL-06`, `AC-GL-07`, `AC-GL-08`)
  - Given: Fixtures with (a) `1` ripe + `1` growing `hoang_tinh_sam` for `qty = 2`, (b) away-from-home cultivator with and without Cap `#14`, (c) `1` dual-element `Wood + Fire` (`value = 15`) herb vs. `Wood 10 + Fire 10` recipe, (d) recipe requiring `fuel = 25` with `10 LT` vs. `25 LT`, and (e) continent world with hidden city/herb ground + sealed secret realm + known herb ground
  - When: Calling `Advisor.ingredient_status()`, `next_plant()`, `_craft_goals()`, `nearest_work_place()`, `next_hop()`, and `herb_ground_for()`, then mutating the Dictionary returned by `herb_ground_for()`
  - Then: `have == 1` (`have + growing == 2`, no 3rd seed); away-from-home without Cap `#14` sets `command == ""`, `at_home_required == true`, and keeps `seed_price == 15` (with Cap `#14`, emits remote commands); dual-element herb counts once leaving `Fire 10` shortfall; main herb excluded from companion totals; `_craft_goals()` gates on `linh_thach >= fuel`; hidden/sealed places never returned; `TravelGrid` dictates continent distance; and mutating `herb_ground_for()` output leaves `WorldDB` untouched.
  - Edge cases: Off-continent test fixture without `TravelGrid` falls back to knowledge-filtered road BFS cleanly.
- **AC-3**: Unified lifespan thresholds, unrated power guard & bounded `_read_cache` (`AC-GL-10`, `AC-GL-11`, `AC-GL-30`)
  - Given: Lifespan fixtures at Qi Refining (`L_cap = 120`: `left = 12.1, 12.0, 5.0`), Nascent Soul (`L_cap = 1000`: `left = 101, 99, 30`), and degenerate `L_cap = 0.0`; unrated-to-rated transition (`-1 -> 1250`); and cache-overflow fixture inserting `> 128` keys into `GameSession._read_cache`
  - When: Evaluating lifespan severity in `Advisor` and HUD helper, running `StateSnapshot.take()/diff()` and `MapScreen._refresh_boxes()`, and running mutating actions / `to_dict()` / `load_dict()`
  - Then: `Advisor` and HUD agree on `"none"` / `"warn"` / `"urgent"` across all boundaries (`L_cap = 0.0 -> "urgent"` with zero error); `diff()` emits `"power_rated"` with `delta == 0` (never `+1251`) and snapshot includes `"name"`/`"player_name"`; `_read_cache.size() <= 128`, clears on mutation/`new_game`/`load_dict`, never appears in `to_dict()`, and static scan confirms zero `static var` caches on `Advisor`/`GameQuery`.
  - Edge cases: Second transition from rated `1250 -> 1300` emits normal numeric `"power"` delta `+50`.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/session/guidance_phase_b1_test.gd` — 12/12 passed (0 errors, 0 failures, 0 orphans, exit code 0)
- Read-only purity: `tests/unit/session/session_reads_test.gd` — 23/23 passed (0 errors, 0 failures, 0 orphans, exit code 0)
- ADR-0006 frontend & gameplay isolation: `tests/integration/ui/ui_frontend_rule_test.gd` — 2/2 passed (0 errors, 0 failures, 0 orphans, exit code 0)
- Save/load hardening regression: `tests/unit/session/save_load_hardening_test.gd` — 9/9 passed (0 errors, 0 failures, 0 orphans, exit code 0)
- Achievements query regression: `tests/unit/meta/achievements_query_test.gd` — 4/4 passed (0 errors, 0 failures, 0 orphans, exit code 0)
- Progression edges perk-pick regression: `tests/integration/cultivation/progression_edges_perk_pick_test.gd` — 4/4 passed (0 errors, 0 failures, 0 orphans, exit code 0)
- GameQuery compliance regression: `tests/unit/session/game_query_compliance_test.gd` — 6/6 passed (0 errors, 0 failures, 0 orphans, exit code 0)
- Advisor goals regression: `tests/unit/session/advisor_goals_test.gd` — 12/12 passed (0 errors, 0 failures, 0 orphans, exit code 0)

**Status**: [x] Verified and passing under headless GdUnit4 (Godot 4.7.1)

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/m2-guidance-and-dao-do/story-002-plant-plan-apply-action-w2-and-retreat-until-ripe.md`, `production/epics/m2-guidance-and-dao-do/story-003-q4-combat-odds-w6-and-dual-diagram-presets.md`, `production/epics/m2-guidance-and-dao-do/story-004-structured-alerts-modern-migrations-focus-and-onboarding.md`
