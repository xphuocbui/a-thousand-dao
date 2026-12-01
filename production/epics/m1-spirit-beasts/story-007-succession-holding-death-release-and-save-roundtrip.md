# Story 007: Continue-Mode Succession Holding, Companion Release, Codex & Save/Load v3 Round-Trip

> **Epic**: Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/spirit-beasts.md` (Rules 6, 8, 10; Edge Cases; `AC-SB-14b`, `AC-SB-14c`, `AC-SB-22`)
**Requirement**: `TR-save-001`, `TR-save-002`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0002: Random Streams`
**ADR Decision Summary**: All extended `WorldDB` beast fields, `Character.insect_colonies`, and Continue-mode `"succession"` held companion state persist under `SAVE_VERSION = 3` additive idempotent migrations with JSON-normalized deep-equal round-trips (`ADR-0011`), executing off-thread safely under `GameSession` (`ADR-0006`) without disturbing deterministic RNG state (`ADR-0002`).
**ADR Version**: `ADR-0011`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0002`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `SaveStore`, `JSON`, `WorldDB`, `Character`, and `Codex` are plain GDScript (`LOW` risk; `Dictionary.duplicate(true)` verified on Godot 4.7.1 via Probe #1); `ADR-0011` / `ADR-0006` carry `MEDIUM` risk for `BackgroundCall` off-thread save/load teardown and `JSON.parse()` `int -> float` widening requiring explicit `int` casts in domain deserializers.

**Control Manifest Rules (this layer)**:
- Required: Persist under `SAVE_VERSION = 3` with additive idempotent load-time migrations (never bumping to `SAVE_VERSION = 4` for additive fields); serialize saves via `JSON.stringify(data, "", false, true)` and cast deserialized integer keys/fields (`realm_index`, `stage`, `loyalty`, `injured_seasons`, `tier`, `count`, `deploy_count`, `breed_target`, `dormant_seasons`, `prepaid_feed_lt`) back to `int`; keep `CodexStore` strictly outside save slots; enforce pre-mutation `(life_over, playthrough_status, playthrough_mode, player.alive, ...)` validation on load.
- Forbidden: Never bump `SAVE_VERSION` to 4 for additive companion fields, never settle material estate or release surviving beasts prematurely during Continue-mode `_end_life()`, never roll back `CodexStore` on older save loads, and never mutate `owner_id` on `WorldDB` records without `db.put()`.
- Guardrail: Save & load round-trip stays `<= 2.0 s` p95 off the main thread and snapshot size `<= 25 MiB` (adding lightweight `insect_colonies` and beast fields adds `< 5 KB` to save payload; no performance regression expected).

---

## Acceptance Criteria

*From GDD `design/gdd/spirit-beasts.md` (`AC-SB-22`, `AC-SB-14b`, `AC-SB-14c`):*

- [x] **Continue-Mode `"succession"` Holding Window, Chosen-Heir Transfer & Combined Roster Guard (`AC-SB-22`, `AC-SB-14b`)**: On player death in Continue mode (`GameSession._end_life()`, including after failed Heavenly Tribulation where F6 `loss` runs strictly BEFORE `_end_life()`), `is_natal` clears to `false` on any Natal Spirit Beast (recording death-time `was_natal` priority) while BOTH post-refund material estate (`purse_dead`/items per `codex-karmic-carryover.md` Rule 4a Formula D) AND all surviving beasts (`owner_id == dead_player.id`) and `dead_player.insect_colonies` remain held intact across saveable `playthrough_status == "succession"` (`0` premature settlement or wild release); calling `succeed_heir(heir_id)` settles BOTH held material estate and eligible held companions to the chosen `heir_id` (even when `Inheritance.heir_of` named a different default NPC heir), transferring up to `max(0, heir.beast_slots_total - heir_existing_beasts.size())` eligible beasts (`realm_index <= min(4, heir.realm_index + 1)`) sorted by `(was_natal desc, realm_index desc, stage desc, bond_years desc, id asc)` with `owner_id = heir_id, is_natal = false, bond_years = 0, loyalty = 60` while releasing excess-realm/over-slot beasts to wilds, transferring eligible colonies (`tier <= min(4, heir.realm_index + 1)`, skipping duplicate `species_id`) in `mode = "maintain"` and holding higher-tier colonies in remaining free slots up to `heir.colony_slots_total` as `mode = "dormant", heirloom_locked = true, deploy_count = 0, dormant_seasons = 0` (pausing `dormant_seasons` across `> 8` seasons with `has_active_pen == false` so `0` decay occurs and unlocking at the required realm causes `0` immediate decay), clearing `dead_player.insect_colonies = []`, and enforcing the combined heir roster guard (`pre-existing + inherited`: max 1 active `+1` Spirit Beast, and under Cap `#17` max 1 active companion total setting `active_in_combat = false` on extra beasts AND `deploy_count = 0` on extra colonies).
- [x] **Rebirth, End Playthrough & One-Life Companion Release (`AC-SB-22`)**: Calling either `GameSession.succeed_rebirth()` or `GameSession.end_playthrough()` from `"succession"`, or dying in One-Life mode inside `GameSession._end_life()`, settles the held material estate via Living World Tick Rule 9 / Formula F (`Inheritance.heir_of` if any, else sect treasury / `W_dead`, plus `items_on_death`), releases all surviving beasts owned by `dead_player.id` / `last_death.player_id` to the wilds (`owner_id = ""`, `is_natal = false`), and clears `dead_player.insect_colonies = []`.
- [x] **3-Group `Codex.BOOK_BEASTS` & Owned-Beast Travel Relocation (`AC-SB-22`)**: `Codex._authored_catalogue(BOOK_BEASTS)` loads all three groups — (a) the 21 authored beasts from `world_history.json` (`key`), (b) the 8 Spirit Beast Families (`"family:" + family_id` from `creatures_linh_thu.json` v2), and (c) the 8 Spirit Insect species (`"insect:" + species_id` from `creatures_linh_trung.json`) — and records each cleanly; and `travel`, `teleport()`, and `blink()` update `location_id` for every living owned Spirit Beast automatically.
- [x] **`SAVE_VERSION = 3` Serialization, Additive Migration Defaults & Save/Load Round-Trip (`AC-SB-14c`, `TR-save-001`, `TR-save-002`)**: `Character.to_dict()`/`from_dict()`, `WorldDB`, and `GameSession` round-trip all 21 authored beasts (`tags`, `stage`, `linh_can`, `combat`, `bond`, `family_id`, `tu_vi`, `is_natal`, `bond_years`, `injured_seasons`, `injured_this_season`, `hatched_this_season`, `advance_insight_pp`, `active_in_combat`, `nickname`), all `Character.insect_colonies` fields (`id`, `species_id`, `tier`, `count`, `mode`, `deploy_count`, `breed_target`, `diet_credit`, `stone_substitute`, `sovereign`, `evolve_insight_pp`, `dormant_seasons`, `prepaid_feed_lt`, `hatched_this_season`, `evolved_this_season`, `heirloom_locked`), and an active `"succession"` holding snapshot with JSON-normalized deep equality (`int` fields cast back cleanly on load) under `SAVE_VERSION = 3` (`<= 2.0 s` p95 save/load budget preserved), while loading a pre-v2-beasts `SAVE_VERSION = 3` save applies additive idempotent defaults (`active_in_combat = true`, `insect_colonies = []`, `injured_seasons = 0`, `tu_vi = 0.0`, same-turn flags `false`).

---

## Implementation Notes

*Derived from `ADR-0011`, `ADR-0006`, and `ADR-0002` Implementation Guidelines:*

- In `src/gameplay/session/game_session.gd`, store the death-time `was_natal` beast ID (and any needed holding metadata) inside `last_death` during Continue-mode `_end_life()` before clearing `is_natal = false` on the live `WorldDB` beast record, so reloading a save made during `playthrough_status == "succession"` preserves exact `(was_natal desc, realm_index desc, stage desc, bond_years desc, id asc)` sorting on `succeed_heir(heir_id)`.
- In `src/gameplay/character/character.gd` (`to_dict()` / `from_dict()`), deep-copy `insect_colonies` and cast every numeric field explicitly (`int(...)` for integer fields, `float(...)` for `diet_credit` and `evolve_insight_pp`, `bool(...)` for flags) to eliminate Godot `JSON.parse()` float-widening drift (`TR-save-001`).
- In `src/gameplay/world/travel.gd` and `GameSession` teleport/blink helpers, sync `beast["location_id"] = c.location_id` via `db.put("people", beast)` for every living owned beast in `c.beasts`.
- Keep `Codex._authored_catalogue(BOOK_BEASTS)` driven strictly from frozen `GameData` (`world_history`, `creatures_linh_thu`, `creatures_linh_trung`).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 004: NPC death beast release inside `WorldTicker.npc_death()` / `old_age_death()`.
- Story 006: F6 combat attrition/injury math itself (consumed here on Continue-mode Tribulation death handoff).
- Story 008: `GameSession` companion management commands and `GameQuery.beasts(session)`.
- Story 009: `BeastsWindow` read-only `"succession"` / ended-life UI display.

---

## Files

*Implemented code and test files:*

- `src/gameplay/session/game_session.gd` (modified — Continue-mode `"succession"` holding window, `last_death` holding metadata, unified chosen-heir Formula D + companion transfer, `succeed_rebirth()` / `end_playthrough()` / One-Life release & Rule 9 / Formula F settlement, Tribulation F6 post-run handoff, breakthrough heirloom colony unlock, `travel`/`teleport`/`blink` relocation, `SAVE_VERSION = 3` companion migration hook)
- `src/gameplay/character/character.gd` (modified — `Character.normalize_insect_colony()` shared typed deep-copy/coercion helper used by `to_dict()` and `from_dict()`)
- `src/gameplay/character/beast_keeper.gd` (modified — `BeastKeeper.unlock_eligible_heirloom_colonies()`, `BeastKeeper.enforce_combined_roster_guard()`, `BeastKeeper.migrate_companion_record()`, `sync_purse()` + `db.put()` hardening on `enforce_cap17_auto_bench()` / `apply_post_fight_outcomes()`, `tree_baseline` on `hatch_beast()`)
- `src/gameplay/world/travel.gd` (modified — `Travel.relocate_owned_beasts()` synced via `db.sync_purse()` + `db.put("people", rec)`)
- `src/gameplay/meta/codex.gd` (verified — 3-group `BOOK_BEASTS` catalogue already loads all 37 entries: 21 authored + 8 families + 8 insect species; no changes required)
- `tests/integration/beasts/succession_and_save_roundtrip_test.gd` (new — 6 integration test cases covering AC-1..AC-4 and all QA edge cases)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Continue-mode `"succession"` holding, save/load mid-succession, `succeed_heir(heir_id)` & combined roster guard (`AC-SB-22`, `AC-SB-14b`)
  - Given: Dying Continue-mode owner with CF beast (`+2` above QR heir), 2 FE beasts (`+1`, one Natal), `T2` colony (`+2`), and `T1` colony (`+1`), plus a chosen QR heir (`beast_slots_total = 2` with `1` pre-existing QR beast, `colony_slots_total = 2`) and a different `Inheritance.heir_of` NPC
  - When: Running `_end_life()`, saving & reloading mid-`"succession"`, calling `succeed_heir(heir_id)`, and advancing 10 seasons with `has_active_pen = false`
  - Then: Mid-`"succession"` reload keeps `is_natal == false` while all beasts (`owner_id == dead_player.id`), colonies, and material estate stay intact; `succeed_heir(heir_id)` settles estate + companions to chosen `heir_id`, releases CF beast and 2nd FE beast, transfers former Natal FE beast (`loyalty = 60, is_natal = false`) into the 1 free slot, transfers `T1` colony in `"maintain"`, locks `T2` colony in `"dormant"` with `heirloom_locked = true` and `dormant_seasons == 0` staying `0` with `0` decay across 10 seasons (and `0` decay on FE breakthrough turn); with heir holding Cap `#17`, combined roster guard leaves max 1 active companion total (`active_in_combat = false` on extra beasts AND `deploy_count = 0` on extra colonies).
  - Edge cases: Duplicate `species_id` already owned by heir is skipped cleanly during colony inheritance; failed Continue-mode Tribulation runs F6 `loss` strictly before `_end_life()` enters `"succession"`.
- **AC-2**: `succeed_rebirth()`, `end_playthrough()` & One-Life wild release (`AC-SB-22`)
  - Given: A `"succession"` snapshot with held surviving beasts and colonies, plus a separate One-Life dying player
  - When: Calling `succeed_rebirth()`, `end_playthrough()`, and One-Life `_end_life()`
  - Then: All three settle estate via standard Living World Tick Rule 9 / Formula F, release all surviving beasts (`owner_id == ""`, `is_natal == false`), and clear `dead_player.insect_colonies` to `[]`.
  - Edge cases: Already-dead beasts stay `alive == false` and are not resurrected on release.
- **AC-3**: 3-group `Codex.BOOK_BEASTS` & `travel`/`teleport`/`blink` relocation (`AC-SB-22`)
  - Given: Frozen `GameData` and a player owning 2 living beasts
  - When: Querying `Codex._authored_catalogue(BOOK_BEASTS)`, recording an authored beast, `"family:crane_raptor"`, and `"insect:thiet_khai"`, and calling `travel`, `teleport()`, and `blink()`
  - Then: All 37 catalogue entries (21 authored + 8 families + 8 insect species) resolve and record cleanly, and every living owned beast's `location_id` equals `player.location_id` after `travel`, `teleport()`, and `blink()`.
  - Edge cases: Dead beasts are not relocated.
- **AC-4**: `SAVE_VERSION = 3` deep-equal round-trip & legacy v3 migration defaults (`AC-SB-14c`, `TR-save-001`)
  - Given: A live session holding all 21 authored beasts, extended player beasts (with `nickname`, `bond_years`, `injured_seasons`, `advance_insight_pp`, same-turn flags), and 2 Insect Colonies (with `prepaid_feed_lt`, `diet_credit`, `evolved_this_season`, `heirloom_locked`), plus a legacy `SAVE_VERSION = 3` fixture missing new companion fields
  - When: Serializing via `SaveStore` JSON (`full_precision = true`) and loading back
  - Then: Full round-trip is deep-equal under JSON-normalized equivalence with `typeof(...) == TYPE_INT` on all integer fields, `SAVE_VERSION == 3` unchanged, and legacy v3 fixture loads cleanly defaulting `active_in_combat = true` and `insect_colonies = []`.
  - Edge cases: `hatched_this_season` / `evolved_this_season` / `injured_this_season` flags round-trip faithfully if saved before Step 13b.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/beasts/succession_and_save_roundtrip_test.gd` — exists and passes under GdUnit4 (`6/6 PASSED`, `0` errors, `0` failures, `0` orphans)
- Regression suites verified under GdUnit4 (`Godot 4.7.1`, `2026-12-01`, `35/35 PASSED`, `0` errors, `0` failures, `0` orphans):
  - `res://tests/integration/beasts/succession_and_save_roundtrip_test.gd`: `6/6 PASSED`
  - `res://tests/integration/beasts/step13b_and_world_ticker_test.gd`: `8/8 PASSED`
  - `res://tests/unit/beasts/spirit_insect_colonies_test.gd`: `8/8 PASSED`
  - `res://tests/unit/session/save_load_hardening_test.gd`: `9/9 PASSED`
  - `res://tests/integration/codex/succession_flow_test.gd`: `4/4 PASSED`

**Status**: [x] Complete — verified 2026-12-01

---

## Dependencies

- Depends on: `production/epics/m1-spirit-beasts/story-003-spirit-beast-lifecycle-contract-and-advancement.md`, `production/epics/m1-spirit-beasts/story-004-step-13b-world-ticker-and-npc-beast-upkeep.md`, `production/epics/m1-spirit-beasts/story-005-spirit-insect-colonies-care-and-devouring-evolution.md`, `production/epics/m1-spirit-beasts/story-006-companion-combat-compilation-and-dual-engine-parity.md`
- Unlocks: `production/epics/m1-spirit-beasts/story-008-game-session-actions-and-game-query-beasts.md`, `production/epics/m1-spirit-beasts/story-009-beasts-window-ui-picker-and-companion-touchpoints.md`
