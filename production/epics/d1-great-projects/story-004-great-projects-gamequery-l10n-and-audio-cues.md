# Story 004: Great Projects Pure-Peek `GameQuery` DTOs, `Loc` Catalogs & Audio Cues

> **Epic**: Great Projects (Đại Công Trình — System #49)
> **Status**: Done
> **Layer**: Core / Presentation
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/great-projects.md` (Core Rule 15; Visual/Audio Requirements; UI Requirements; `AC-GP-25`)
**UX Spec**: `design/ux/province-panel.md` (`Data Requirements`, `Localization Considerations`), `design/ux/hud.md` (Element 36 `GameQuery.map_great_projects`, Chronicle keys, Audio cues), `design/ux/abode-screen.md` (`Data Requirements`, `GameQuery.abode_great_project`), `design/ux/reviews/great-projects-ux-review-log.md` (`B3`, `R3`, `R6`, `A3`)
**Requirement**: `TR-session-001`, `TR-l10n-001`, `TR-ui-001`, `TR-modifiers-001`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0006: GameSession Facade and Frontend Rule`, `ADR-0010: String Externalization, Localization, and TextNorm`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`
**ADR Decision Summary**: Exposes four pure-peek deep-copied (`duplicate(true)`) `GameQuery` projection methods (`province_great_projects`, `great_project_access`, `abode_great_project`, `map_great_projects`) backed by one shared 33-key canonical Great Project record helper (`UX R6`), externalizes every shared domain key (`gp.*`, `history.great_project_*`) and screen-local chrome key (`ui.{province.gp,hud.gp,abode.monument}.*`) into `assets/l10n/ui/en.po` and `assets/l10n/ui/vi.po` (`UX B3`, `ADR-0010`), and registers the three Great Project SFX cues (`sfx_gp_pledge`, `sfx_gp_stage_complete`, `sfx_gp_setback`) in `assets/data/audio_config.json`.
**ADR Version**: `ADR-0006`: `2026-11-29`; `ADR-0010`: `2026-11-29`; `ADR-0013`: `2026-11-29`; `ADR-0012`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: LOW
**Engine Notes**: Direct `.po` loading via `ResourceLoader.load() as Translation` into isolated `TranslationDomain` (`&"game_ui"`) is verified on Godot 4.7.1 (`ADR-0010` Probe #5; never use `OptimizedTranslation.generate()`). Pure-JSON `Dictionary`/`Array` trees copy cleanly with `duplicate(true)` (`ADR-0006` Probe #1).

**Control Manifest Rules (this layer)**:
- Required: Keep every `GameQuery` method stateless `static func` returning deep copies (`duplicate(true)`) with zero writes to `WorldDB`, zero draws from `session.rng`, and byte-identical `session.to_dict()` before/after; format all formula breakdowns strictly as structured `Breakdown.to_dict().steps` metadata (`ADR-0013`); enforce canonical shared `gp.*` namespace (`gp.kind.<key>.{name, name_han, stage.<n>, perk_name, perk_desc}`, `gp.state.*`, `gp.work.*`, `gp.maintenance.*`, `gp.access.*`, `gp.refusal.*`, `history.great_project_*`) plus screen-local `ui.province.gp.*`, `ui.hud.gp.*`, `ui.abode.monument.*` (`UX B3`, zero `ui.gp.*`); keep `audio_config.json` pure JSON loaded via `DataRegistry`.
- Forbidden: Never add `static var` caches on `GameQuery`; never return plain-text `Breakdown.lines()` or `Breakdown.fmt()` strings as the UI payload; never invent duplicate `ui.gp.*` keys; never inline multi-locale strings inside `assets/data/great_projects.json`; never add bare `tr()` or `TranslationServer.translate()` calls.
- Guardrail: `GameQuery.province_great_projects`, `great_project_access`, `abode_great_project`, and `map_great_projects` each execute in `< 5 ms` warm (sparse over `db.table("great_projects")`); `run_l10n_ci.py --skip-godot` passes with `C_ui = 1.0000`, `K_collision = 0`, `violations = 0`.

---

## Acceptance Criteria

*From GDD `design/gdd/great-projects.md` (Rule 15, Visual/Audio Requirements, `AC-GP-25`) and UX specs (`province-panel.md`, `hud.md`, `abode-screen.md`, `UX B3`, `R3`, `R6`, `A3`):*

- [x] **Shared 33-Key Pure-Peek `GameQuery` Projections (`TR-session-001`, `TR-modifiers-001`, `UX R3`, `R6`)**: `src/gameplay/session/game_query.gd` implements one shared internal record-projection helper feeding all 4 public pure-peek methods:
  - `GameQuery.province_great_projects(s, province_id) -> Array[Dictionary]` (ordered by ascending numeric `continent_id`, fallback `place_id`; returns `[]` for non-eligible provinces; includes all 33 canonical unified DTO fields including `max_stages`, `holder_id`, `holder_kind`, `upkeep_breakdown`, `lever_breakdowns`, `perk_name`, `perk_desc`, `perk_breakdown`, `candidate_kinds`, `stage_sprite_key`, `has_custom_stage_art`, `far_map_emblem_active`, and sets `can_pledge = false` / `can_start_work = false` when `holder_kind == "player"` for `ProvinceWindow` Option A read-only parity).
  - `GameQuery.great_project_access(s, place_id) -> Dictionary` (all 7 F5 access statuses, cadence, `fee_breakdown`, `perk_breakdown`, `pass_enabled`, `auto_paused`, `auto_pause_reason`, `can_toggle`, `toggle_refusal_reason`).
  - `GameQuery.abode_great_project(s) -> Dictionary` (Phase-2 `has_home`, `home_kind`, `here`, `unlocked`, `lock_reason_key`, `is_founded_sect_seat`, `req`, `grade_drop_parity_active`, `free_lvl`, `free_lvl_source`, `province_project_busy`, `tho_cut`, `candidate_kinds`, and `record` using the exact shared 33-key helper; plus `gp_upkeep_cut` field populated on `Tụ Linh Trận` rows inside `GameQuery.abode(s)`).
  - `GameQuery.map_great_projects(s) -> Array[Dictionary]` (sparse over `db.table("great_projects")`, filtered by `MapKnowledge.knows_place`, carrying `place_id`, `continent_id`, `province_id`, `kind`, `stage`, `max_stages`, `refinement`, `effective_stage`, `standing_state`, `work_phase`, `work_mode`, `seasons_left`, `unpaid_seasons`, `holder_id`, `holder_kind`, `holder_name`, `is_patron`, `stage_sprite_key`, `has_custom_stage_art`, `far_map_emblem_active`, `perk_name`, `perk_desc`).
  - Every method returns `duplicate(true)`, mutates zero `WorldDB` or `session.rng` state (`session.to_dict()` byte-identical before/after), and returns structured `Breakdown.to_dict().steps` metadata (`ADR-0013`).
- [x] **Canonical `en.po` & `vi.po` Localization Catalogs (`TR-l10n-001`, `TR-ui-001`, `AC-GP-25`, `UX B3`, `A3`)**: `assets/l10n/ui/en.po` and `assets/l10n/ui/vi.po` contain complete, natural English and Vietnamese translations for every canonical shared key (`gp.kind.<key>.{name, name_han, stage.<n>, perk_name, perk_desc}` across all 10 kinds and 35 stages, `gp.state.*`, `gp.work.*`, `gp.maintenance.*`, `gp.access.*`, `gp.refusal.*` including explicit `abode_requirements_not_met -> gp.refusal.grade_or_density_low` mapping per `UX A3`, `history.great_project_{founded, stage, completed, refined, setback, repaired, decayed}`) and every screen-local key (`ui.province.gp.*`, `ui.hud.gp.*`, `ui.abode.monument.*`), with zero `ui.gp.*` keys and zero glossary/plural/token violations.
- [x] **Audio Cue Configuration (`TR-config-001`)**: `assets/data/audio_config.json` registers `sfx_gp_pledge`, `sfx_gp_stage_complete`, and `sfx_gp_setback` under `sfx.cues`, passing `DataRegistry` schema validation and existing `audio_integration_test.gd`.
- [x] **L10n CI & Unit Verification (`AC-GP-25`)**: `python -I tools/l10n/run_l10n_ci.py --skip-godot` exits `0` with `C_ui = 1.0000`, `K_collision = 0`, and `violations = 0`; `tests/unit/ui/great_projects_query_and_l10n_test.gd` verifies all 4 `GameQuery` methods' pure-peek deep-copy invariance, exact 33-key DTO parity between `province_great_projects` and `abode_great_project.record`, live `vi <-> en` key resolution with zero `[MISSING:...]` sentinels, and `audio_config.json` cue registration.

---

## Implementation Notes

*Measured baseline files (`game_query.gd`: `7,279` nb / `1,395` br; `assets/l10n/ui/en.po`: `10,138` lines / `3,369` msgids; `assets/l10n/ui/vi.po`: `10,134` lines / `3,369` msgids; `assets/data/audio_config.json`: `132` lines):*

- **Exact `en.po` / `vi.po` Path:** Note that Tier-1 `.po` catalogs live under `assets/l10n/ui/en.po` and `assets/l10n/ui/vi.po` (confirmed in repo). Keep `en.po` and `vi.po` 1-to-1 aligned in `msgid` count and named `{token}` placeholders so `tools/l10n/run_l10n_ci.py --skip-godot` reports `C_ui = 1.0000` and `0` violations.
- **Explicit Backend Reason → Loc Key Mapping (`UX A3`):** Provide a single pure helper (e.g., `GreatProjects.refusal_loc_key(reason: String) -> String`) mapping backend error codes (`abode_requirements_not_met -> gp.refusal.grade_or_density_low`, `below_min_pledge -> gp.refusal.below_min_pledge`, `exceeds_remaining -> gp.refusal.exceeds_remaining`, `insufficient_stones -> gp.refusal.insufficient_stones`, `hostile_or_war -> gp.refusal.hostile_or_war`, `sect_closed -> gp.refusal.sect_closed`, `province_project_busy -> gp.refusal.province_project_busy`, `look_only_lock -> gp.refusal.look_only_lock`, `away -> gp.refusal.away`, `ineligible_terrain -> gp.refusal.ineligible_terrain`) so `ProvinceWindow` and `AbodeScreen` never drift.
- **Stage Manifest Lookup Without Direct `FileAccess` in `src/ui/`:** Load `assets/map/places/stages/manifest.json` index once through `GameQuery` / `GreatProjects` (or `MapView`'s manifest helper) so `stage_sprite_key` and `has_custom_stage_art` are precomputed directly inside the `GameQuery` DTO.
- **Pure-Peek Discipline:** Use `WorldDB.peek_record` where applicable and return `res.duplicate(true)` from all 4 `GameQuery` methods so mutating the returned Dictionary in UI code can never touch `WorldDB`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 005: Rendering map overlays (`MapView`, `MapScreen`, `PlacesPanel`), Chronicle/Z1a alert jumps, and firing audio cues on map events.
- Story 006: Building `ProvinceWindow` Great Project cards / Pledge Stepper / Active Perk Banner and `AbodeScreen` `Monument` UI.
- Story 007: 400-season multi-seed `world_sim` balance & performance gate.

---

## Files

*Expected code, localization, config, and test files:*

- `src/gameplay/session/game_query.gd` (modify — shared 33-key projection helper + `province_great_projects`, `great_project_access`, `abode_great_project`, `map_great_projects`, plus `gp_upkeep_cut` inside `abode(s)`)
- `src/gameplay/world/great_projects.gd` (modify — add `refusal_loc_key()` mapping helper if not already present)
- `assets/l10n/ui/en.po` (modify — add all canonical `gp.*`, `history.great_project_*`, `ui.province.gp.*`, `ui.hud.gp.*`, `ui.abode.monument.*` entries)
- `assets/l10n/ui/vi.po` (modify — add matching Vietnamese translations for every new `msgid`)
- `assets/data/audio_config.json` (modify — add `sfx_gp_pledge`, `sfx_gp_stage_complete`, `sfx_gp_setback` to `sfx.cues`)
- `tests/unit/ui/great_projects_query_and_l10n_test.gd` (new — GdUnit4 test covering pure-peek deep-copy invariance, 33-key DTO parity, `en`/`vi` `Loc` resolution, `AC-GP-25`, and audio cue config)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Pure-peek deep-copy & state invariance across all 4 `GameQuery` methods (`TR-session-001`, `UX R3`, `R6`)
  - Setup: Call `province_great_projects`, `great_project_access`, `abode_great_project`, and `map_great_projects` on a seeded `GameSession` containing Year-0 landmarks, a funding pool, and a Phase-2 own-ground monument; mutate every field of the returned DTOs in-place.
  - Verify: `session.to_dict()` and `session.rng.state` are byte-identical before/after; mutating returned DTOs does not mutate `WorldDB`; `province_great_projects` and `abode_great_project.record` share all 33 canonical keys identically; `holder_kind == "player"` sets `can_pledge = false` / `can_start_work = false` in `province_great_projects`; `map_great_projects` excludes unknown places (`MapKnowledge.knows_place == false`).
  - Pass condition: 100% pure-peek, deep-copy, and DTO-schema assertions pass.
- **AC-2**: `Loc` catalog parity, `en`/`vi` hot-switch & `run_l10n_ci.py` gate (`TR-l10n-001`, `AC-GP-25`)
  - Setup: Run `python -I tools/l10n/run_l10n_ci.py --skip-godot` and load both `en` and `vi` via injected `Loc` in `great_projects_query_and_l10n_test.gd`.
  - Verify: Every `gp.kind.*`, `gp.state.*`, `gp.work.*`, `gp.maintenance.*`, `gp.access.*`, `gp.refusal.*`, `history.great_project_*`, `ui.province.gp.*`, `ui.hud.gp.*`, and `ui.abode.monument.*` key resolves cleanly in both `en` and `vi` with zero `[MISSING:...]` sentinels and `0` `ui.gp.*` keys; `run_l10n_ci.py` reports `C_ui = 1.0000`, `K_collision = 0`, `violations = 0`.
  - Pass condition: Both `run_l10n_ci.py` and GdUnit4 assertions exit `0`.
- **AC-3**: `audio_config.json` Great Project cue registration (`TR-config-001`)
  - Setup: Load `assets/data/audio_config.json` through `DataRegistry` and run `tests/unit/ui/audio_integration_test.gd`.
  - Verify: `sfx_gp_pledge`, `sfx_gp_stage_complete`, and `sfx_gp_setback` exist in `sfx.cues` with valid numeric keys and pass `DataRegistry.validate_json_value()` + freeze.
  - Pass condition: Audio config and integration assertions pass with `0` errors.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- L10n CI gate: `python -I tools/l10n/run_l10n_ci.py --skip-godot` (`C_ui = 1.0000`, `K_collision = 0`, `violations = 0`, exit code `0`)
- Automated GdUnit4 suite: `python -I tools/run-tests-balanced.py tests/unit/ui/great_projects_query_and_l10n_test.gd tests/unit/ui/audio_integration_test.gd tests/unit/session/session_reads_test.gd` (exit code `0`, `0` failures, `0` orphans)

**Status**: [x] Verified (2026-12-02: `run_l10n_ci.py --skip-godot` PASS `C_ui(vi/en)=1.0000/1.0000`, `K_collision=0`, `violations=0`; GdUnit4 13 suites / 75 cases PASS, 0 failures, 0 orphans)

---

## Dependencies

- Depends on: `production/epics/d1-great-projects/story-003-great-projects-levers-and-signature-perks.md`
- Unlocks: `production/epics/d1-great-projects/story-005-great-projects-map-overlays-and-chronicle-hud.md`, `production/epics/d1-great-projects/story-006-great-projects-province-panel-and-abode-ui.md`
