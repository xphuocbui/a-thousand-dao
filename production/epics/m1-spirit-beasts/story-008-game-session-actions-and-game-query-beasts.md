# Story 008: GameSession Companion Commands, Pure-Peek GameQuery & Advisor v2 Migration

> **Epic**: Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/spirit-beasts.md` (Rules 2, 6, 8, 11; UI Requirements; `AC-SB-14a`, `AC-SB-15`)
**UX Spec**: `design/ux/beasts-window.md` (§8 Data Requirements, §9 Events Fired & Session Actions; `AC-BW-01`, `AC-BW-04`, `AC-BW-10`)
**Requirement**: `TR-session-001`, `TR-modifiers-001`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0002: Random Streams`, `ADR-0014: World Scale, Tick Order & Simulation Budget`
**ADR Decision Summary**: Every mutating companion command executes off-thread via `GameSession` returning `{ok, reason, events}` while every UI read goes through pure-peek stateless `GameQuery` methods returning deep copies (`duplicate(true)`) with pre-computed `Breakdown.to_dict()` payloads cached ephemerally in `GameSession._read_cache` keyed by `state_revision` (`ADR-0006`, `ADR-0013`), leaving `session.to_dict()` and `session.rng` byte-identical (`ADR-0002`) and handling S11-compacted dead beasts cleanly (`ADR-0014`).
**ADR Version**: `ADR-0006`: `2026-11-29`; `ADR-0013`: `2026-11-29`; `ADR-0002`: `2026-11-29`; `ADR-0014`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `Dictionary.duplicate(true)` and `Array.duplicate(true)` are empirically verified on Godot 4.7.1 for nested JSON deep copies (`godot-471-api-probes-2026-11-29.md` Probe #1); `ADR-0006` carries `MEDIUM` risk for `BackgroundCall` single-job thread safety and non-Dictionary failure handling.

**Control Manifest Rules (this layer)**:
- Required: Mark every `GameSession` method `## Action.`, `## Job.`, `## Read-only.`, or internal; enforce `GameQuery.beasts(session)` and `GameQuery.companion_materials(session, target_kind, target_id)` as pure-peek `static func`s returning `duplicate(true)` deep copies with `0` `StatSheet`/`Breakdown` rebuilds on hover; memoize strictly inside non-serialized `GameSession._read_cache` keyed by `state_revision`; normalize nicknames via Foundation `TextNorm.to_nfc()`; consume `result.events` rather than `GameSession` signals.
- Forbidden: Never mutate `WorldDB`, `Character`, or `session.rng` inside `GameQuery`/`StateSnapshot`/`Advisor`; never expose live `WorldDB` dicts or `StatSheet` instances to `src/ui/`; never retain legacy v1 `feed_cost` readers in `Advisor`.
- Guardrail: `GameQuery.beasts(session)` completes in `< 50 ms` headless with 4 owned Spirit Beasts and 4 Insect Colonies (`AC-BW-01`); `StatSheet.build()` `< 0.5 ms` per refresh.

---

## Acceptance Criteria

*From GDD `design/gdd/spirit-beasts.md` (`AC-SB-14a`, `AC-SB-15`) and UX Spec `design/ux/beasts-window.md` (§8–§9, `AC-BW-01`, `AC-BW-04`, `AC-BW-10`):*

- [x] **Complete `GameSession` Companion Command Facade (`AC-SB-14a`, `beasts-window.md` §9)**: `GameSession` exposes all 0-season `## Action.` commands (`toggle_beast_active`, `rename_beast` [normalizing via `TextNorm.to_nfc()`, trimming `<= 24` UTF-8 chars, resetting `nickname = ""` on empty/whitespace, refusing authored beasts], `release_beast(beast_id, confirm_violent)`, `set_colony_mode(colony_id, mode, confirm_wake)`, `reorder_colony(colony_id, delta)`, `set_colony_deploy(colony_id, deploy_count)`, `set_colony_breed_target(colony_id, target)`, `set_colony_stone_substitute(colony_id, enabled)`, `cull_colony(colony_id, keep_count)`, `disband_colony(colony_id)`, `buy_sect_starter_companion(sect_id, offer_kind)`) and all 1-season `## Job.` commands (`hatch_beast`, `hatch_insect`, `advance_beast`, `bind_natal_beast`, `unbind_natal_beast`, `tend_beast`, `evolve_swarm`), each returning `{ok: bool, reason: String, events: Array}` with explicit refusal reasons (`insufficient_stones`, `slots_full`, `realm_too_high`, `duplicate_species`, `cross_realm_beast_cap_reached`, `beast_injured`, `beast_healthy_and_loyal`, `loyalty_too_low`, `natal_slot_occupied`, `colony_dormant`, `prepaid_rehibernate_locked`, `heirloom_locked`, `invalid_cull_count`, `focus_low`, `event_waiting`), enforcing Cap `#17` 1-click radio swap (emitting `companion_auto_benched` event) and read-only refusal during `"succession"` / `"ended"` life.
- [x] **Pure-Peek `GameQuery.beasts(session)` & `GameQuery.companion_materials(...)` (`AC-BW-01`, `AC-BW-04`, `AC-BW-10`)**: `GameQuery.beasts(session)` returns a deep-copied snapshot (`capacity`, `swarm_budget` incl. reverse-priority Overload `trims` with `zeroed_stump`, `mastery`, `vitality`, `pen` incl. `"fading"` state, `mount` active + fallback, `beasts[]` with all fields & dead-history `{dead: true, name, codex_key}` fallback for S11-compacted beasts, `colonies[]` in priority order with `rare_aged_skipped_count` & `coverage_state`, and all **7 pre-computed structured `Breakdown.to_dict()` payloads** [Capacity, `B_swarm`/Load, F2 Odds, F3/F5 Combat Contribution, F4/F5 Seasonal Feed & Diet incl. total `Σ feed` & Step 13b payment order, `"Companion Vitality / Endurance"`, Mount Travel Bonus]); `GameQuery.companion_materials(session, target_kind, target_id)` returns the deep-copied eligible/ineligible inventory pool (`target_value`, `min_rarity`, `needs_beast_catalyst`, `fuel_lt`, `odds_breakdown`, `items[]` with `credit_value` & `ineligible_reason`, `preview_success_count`, `preview_fail_count`, `p_sovereign`, `already_sovereign`); calling either method leaves `session.to_dict()` and `session.rng` byte-identical, mutating the returned dictionary never affects session state, and `GameQuery.beasts(session)` completes in `< 50 ms` headless with 4 owned beasts and 4 colonies.
- [x] **Legacy `Advisor` / `StateSnapshot` v2 Migration (`spirit-beasts.md` Rule 2)**: Legacy v1 `beasts.feed_cost()` usage in `src/gameplay/session/advisor.gd` is replaced with v2 companion seasonal feed & colony upkeep reads, and `StateSnapshot.of(session)` exposes read-only companion summary/guard flags (`look_only`, `focus_yield_share`, `playthrough_status`, `life_over`, companion counts/overload/injury/unfed flags) without mutating session state or adding M2 `#35` Advisor UI alerts.

---

## Implementation Notes

*Derived from `ADR-0006`, `ADR-0013`, `ADR-0002`, and `ADR-0014` Implementation Guidelines:*

- Memoize `GameQuery.beasts(session)` inside `session._read_cache` keyed by `state_revision`, returning `cached.duplicate(true)` so repeated opens within the same revision avoid rebuilding `StatSheet` while still preserving caller isolation (`ADR-0006`).
- Pre-compute every `Breakdown.to_dict()` inside `GameQuery.beasts(session)` and `GameQuery.companion_materials(...)` once per refresh so `BeastsWindow` hover frames perform `0` `StatSheet`/`Breakdown` rebuilds.
- Keep `rename_beast` validating `not beast.get("is_authored", false)` (checking `str(beast.get("key", "")) != ""`), applying `TextNorm.to_nfc(raw).strip_edges()`, and enforcing `<= 24` Unicode characters (resetting `nickname = ""` when empty).
- Ensure `GameQuery.beasts(session)` checks `Codex.BOOK_BEASTS` / `last_death` metadata when a `subject_id` points to a dead or S11-compacted beast so `WindowHost` history navigation never crashes (`beasts-window.md` Open Question 4).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 002–007: Underlying `BeastKeeper`, `WorldTicker`, `FighterCompiler`, and `SaveStore` domain logic (called by these facade methods).
- Story 009: `BeastsWindow`, `MapScreen` signal wiring, Z7 modals, and sibling UI windows.
- M2 (`m2-guidance-and-dao-do`): Full `#35` Guidance Layer Group 4 Advisor alert UI/snooze system.

---

## Files

*Implemented code and test files:*

- `src/gameplay/session/game_session.gd`
- `src/gameplay/session/game_query.gd`
- `src/gameplay/session/advisor.gd`
- `src/gameplay/session/state_snapshot.gd`
- `tests/integration/beasts/session_actions_and_game_query_test.gd`

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Complete `GameSession` companion command facade & refusal codes (`AC-SB-14a`, `beasts-window.md` §9)
  - Given: A live `GameSession` with owned beasts (authored + non-authored, Natal + non-Natal), Insect Colonies (breed/maintain/dormant/heirloom_locked), Cap `#17` toggle fixture, blocking event fixture, and low-focus (`0.25`) fixture
  - When: Invoking every 0-season `## Action.` and 1-season `## Job.` companion command for both valid and invalid states
  - Then: Every valid command mutates state cleanly and returns `{ok: true, events: [...]}` (Cap `#17` radio swap emits `companion_auto_benched`; `rename_beast` NFC-normalizes, trims to 24 chars, resets on whitespace, refuses authored beasts); every invalid state returns `{ok: false, reason: <exact_code>}` with zero partial mutation.
  - Edge cases: `"succession"` and `"ended"` life refuse all mutating companion commands.
- **AC-2**: `GameQuery.beasts()` & `GameQuery.companion_materials()` purity, deep-copy isolation, 7 Breakdowns & `< 50 ms` budget (`AC-BW-01`, `AC-BW-04`, `AC-BW-10`)
  - Given: A live `GameSession` with 4 owned Spirit Beasts and 4 Insect Colonies (including overloaded deploy and mixed eligible/ineligible inventory)
  - When: Snapshotting `session.to_dict()` and `session.rng.state`, calling `GameQuery.beasts(s)` and `GameQuery.companion_materials(s, "colony", col_id)`, mutating returned dicts aggressively, and timing `GameQuery.beasts(s)`
  - Then: `session.to_dict()` and `session.rng.state` remain byte-identical before/after; mutating returned dicts does not alter subsequent queries; all 7 `Breakdown.to_dict()` payloads exist with structured `steps`; `companion_materials` reports exact `herb_credit`, `preview_success_count`/`preview_fail_count`, and `ineligible_reason`; and `GameQuery.beasts(s)` completes in `< 50 ms`.
  - Edge cases: Querying a compacted/dead beast ID returns `{dead: true, name, codex_key}` cleanly without null dereference.
- **AC-3**: Legacy `Advisor` / `StateSnapshot` v2 migration
  - Given: A session using `creatures_linh_thu.json` v2 (without legacy v1 `feed_lt_by_realm`) and active beasts + colonies
  - When: Calling `Advisor` and `StateSnapshot.of(session)`
  - Then: Zero missing-key errors occur (legacy v1 `feed_cost` removed), upkeep reflects v2 seasonal bills, and `session.to_dict()`/`session.rng` remain unchanged.
  - Edge cases: Empty beast and colony lists return safe zero defaults without error.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/beasts/session_actions_and_game_query_test.gd` — must exist and pass under GdUnit4

**Status**: [x] Verified 2026-12-01 (GdUnit4 headless on Godot 4.7.1: `4/4` suites, `48/48` cases PASS, `0` errors, `0` failures, `0` orphans):
- `tests/integration/beasts/session_actions_and_game_query_test.gd` (`7/7` PASS; `GameQuery.beasts(4 beasts + 4 colonies, cold)` = `12.999 ms < 50 ms`)
- `tests/integration/beasts/succession_and_save_roundtrip_test.gd` (`6/6` PASS)
- `tests/unit/session/session_reads_test.gd` (`23/23` PASS)
- `tests/unit/session/advisor_goals_test.gd` (`12/12` PASS)

---

## Dependencies

- Depends on: `production/epics/m1-spirit-beasts/story-002-continent-supply-market-and-abode-beast-pen.md`, `production/epics/m1-spirit-beasts/story-003-spirit-beast-lifecycle-contract-and-advancement.md`, `production/epics/m1-spirit-beasts/story-004-step-13b-world-ticker-and-npc-beast-upkeep.md`, `production/epics/m1-spirit-beasts/story-005-spirit-insect-colonies-care-and-devouring-evolution.md`, `production/epics/m1-spirit-beasts/story-006-companion-combat-compilation-and-dual-engine-parity.md`, `production/epics/m1-spirit-beasts/story-007-succession-holding-death-release-and-save-roundtrip.md`
- Unlocks: `production/epics/m1-spirit-beasts/story-009-beasts-window-ui-picker-and-companion-touchpoints.md`
