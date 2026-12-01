# Story 001: Edges Config Hygiene, Event Data Schemas & Bounds-Safe Helpers

> **Epic**: Progression Edges (Thiên Mệnh & Cơ Duyên) (`m2-progression-edges`)
> **Status**: Done
> **Layer**: Core
> **Type**: Config/Data
> **Estimate**: S
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/progression-edges.md` (`#11`, Rules 3, 6, 7, 9b/9d/9g, `AC-PE-13`, `AC-PE-18`, `AC-PE-23`)
**Requirement**: `TR-config-001`, `TR-realms-001`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: Every JSON data file under `assets/data/*.json` loads exclusively through `DataRegistry`/`GameData` with `schema_version >= 1` envelope validation, recursive post-order `freeze()`, and pure-JSON worker serialization (`data.bin`), while realm-indexed config arrays guard strictly against `0 <= r < arr.size()` rather than silently clamping out-of-range realms.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `DataRegistry.load_dir()` / `freeze()` / `validate_json_value()` are empirically verified on Godot 4.7.1 (`ADR-0012` Probes #1–#3): keep all added/edited keys strictly pure JSON (`String` dict keys, valid numbers/booleans/arrays/dicts, no `null` roots), retain integer `schema_version >= 1` (`DataRegistry.is_json_int()`), and rely on `ProgressionEdges` pure `RefCounted` bounds checks (`0 <= realm_index and realm_index < per.size()`).

**Control Manifest Rules (this layer)**:
- Required: Preserve `schema_version >= 1` on every top-level `assets/data/*.json`; route all runtime reads through frozen `DataRegistry`/`GameData` (`gd.file("character_edges")`); guard gate-indexed arrays with `0 <= r and r < arr.size()` (returning `0` out of range, `ADR-0013`).
- Forbidden: Never hardcode realm counts (`5`), max realm index (`4`), or `plan_herb_age_search_cap` / `safe_failure_tam_ma_mult` in GDScript (`ADR-0013`, `ADR-0012`); never alter calibrated `npc.gate_steps` (`0.123/0.078/0.059/0.032`, `0.70/0.70/0.30/0.20`, `edge_power = 6`) or add `"insight"` to `events_budgets.json:co_duyen_effects`.
- Guardrail: `DataRegistry.load_dir()` `< 0.5 ms`, recursive `freeze()` + `validate_json_value()` `< 5 ms`, and `data.bin` snapshot size stays within budget (`ADR-0012`).

---

## Acceptance Criteria

*From GDD `design/gdd/progression-edges.md` (Rules 3, 6, 7, 9b/9d/9g, `AC-PE-13`, `AC-PE-18`, `AC-PE-23`), scoped to this story:*

- [x] **AC-1 (`character_edges.json` hygiene, externalized knobs, Q1 copy, & Q4 config locks — `AC-PE-18`, `AC-PE-23`)**: `assets/data/character_edges.json` retains `schema_version >= 1`, all `8` stable perk IDs verbatim (`dao_cot`, `bat_diet_dao_tam`, `to_truyen_linh_dien`, `co_ngoc_tan_hon`, `thien_do_ky_duyen`, `dan_tam`, `tho_nguyen`, `linh_can_thuan_tinh`), and verbatim `npc.gate_steps` (`base: 0.123/0.078/0.059/0.032`, `max: 0.70/0.70/0.30/0.20`, `edge_power: 6`); removes dead keys `npc.base_step`, `npc.max_step`, `npc.intake_rank_shares`, and unreachable 5th entry `player.co_duyen_per_realm[4]` (leaving `co_duyen_per_realm == [3, 3, 2, 2]`, length `4`); documents `npc.intake_sect_share` as legacy non-continent only in `_doc`; adds `player.safe_failure_tam_ma_mult = 0.5`, `player.plan_herb_age_search_cap = 500.0`, and `co_duyen = {"discovery_scale": 0.5, "discovery_mult_max": 2.0, "detect_chance_cap": 0.99}`; updates `perks[thien_do_ky_duyen].desc` to surface all three Q1 channels (bottleneck frequency, fortuitous event draw weight, and hidden secret discovery); and `world_generation.json:npc_builds.rich_family_upbringings == ["clan_heir", "mortal_noble"]` plus `dao_do_capabilities.json` Cap `#6` `p_step_add == 0.03` (`#22 == 0.05`, `#23 == 0.05`) are verified present and valid.
- [x] **AC-2 (`events_budgets.json` & `events_templates.json` offline *cơ duyên* pool & Q1 tags — `AC-PE-13`)**: `assets/data/events_budgets.json` keeps `co_duyen_effects` strictly `["breakthrough_pill", "plan_herb", "talisman:pha_canh"]` (does **NOT** include `"insight"`) and registers `"needs_breakthrough_herb"`, `"talisman_used"`, and `"has_insight"` in `allowed_conditions`; `assets/data/events_templates.json` adds `"tags": ["co_duyen"]` and `cooldown_seasons: 2` on all bottleneck gift templates, retunes base weights to `co_duyen_di_dan = 45`, `co_duyen_linh_duoc = 40` (gated by `needs_breakthrough_herb: true`), `co_duyen_chi_diem = 15` (with `×0.5` `weight_mods` when holding `pha_canh` via `has_item` OR `talisman_used: true`), adds the 4th `requires_edge: true, requires_bottleneck: true` Deity Transformation insight template `co_duyen_ngo_dao` (`weight = 50`, `cooldown_seasons = 2`, `"tags": ["co_duyen"]`, gated on `realm_min: 3, realm_max: 3` and `has_insight: false`, granting `"insight"`), adds authored biome/origin bottleneck text variants, and tags positive non-bottleneck opportunity pulse templates (e.g., `co_dong_phu`) with `"co_duyen"` strictly respecting `w_base <= 5` and `cooldown_seasons >= 8`.
- [x] **AC-3 (Bounds-safe `ProgressionEdges.co_duyen_limit()` & zero-span `npc_edge_score()` guard — `AC-PE-22`, `AC-PE-23`)**: `ProgressionEdges.co_duyen_limit(gd, realm_index)` returns `0` whenever `realm_index < 0 or realm_index >= per.size()` (removing `clampi`, so `co_duyen_limit(gd, 4) == 0` and `co_duyen_limit(gd, -1) == 0` while `0..3` return `[3, 3, 2, 2]`), and `ProgressionEdges.npc_edge_score(rec, gd)` guards `if float(sr.purity_to) > float(sr.purity_from)` before dividing (yielding `e_root == 0.0` with zero division-by-zero error when misconfigured).

---

## Implementation Notes

*Derived from `ADR-0012`, `ADR-0013`, and `design/gdd/progression-edges.md` Rules 3, 6, 7, 9b/9g:*

- Edit `assets/data/character_edges.json` directly: remove `npc.base_step`, `npc.max_step`, `npc.intake_rank_shares`, and the 5th element of `player.co_duyen_per_realm`; add `player.safe_failure_tam_ma_mult: 0.5`, `player.plan_herb_age_search_cap: 500.0`, and top-level `"co_duyen": {"discovery_scale": 0.5, "discovery_mult_max": 2.0, "detect_chance_cap": 0.99}`; update `thien_do_ky_duyen.desc` and `_doc` (`intake_sect_share` documented as legacy non-continent fallback only).
- In `assets/data/events_budgets.json`, append `"needs_breakthrough_herb"`, `"talisman_used"`, and `"has_insight"` to `allowed_conditions`. Do **not** modify `co_duyen_effects` (`["breakthrough_pill", "plan_herb", "talisman:pha_canh"]`) so baseline non-edge `don_ngo` retains `"insight"`.
- In `assets/data/events_templates.json`, update `co_duyen_di_dan`, `co_duyen_linh_duoc`, and `co_duyen_chi_diem` (weights `45 / 40 / 15`, `cooldown_seasons: 2`, `"tags": ["co_duyen"]`, `needs_breakthrough_herb` condition on `linh_duoc`, `×0.5` `weight_mods` for held `pha_canh` or `talisman_used` on `chi_diem`), add `co_duyen_ngo_dao` (`weight: 50`, `requires_edge: true`, `requires_bottleneck: true`, `cooldown_seasons: 2`, `"tags": ["co_duyen"]`, conditions `realm_min: 3`, `realm_max: 3`, `has_insight: false`, choice granting `{"type": "insight"}` plus decline free-exit choice), add biome/origin vignette text variants, and audit non-bottleneck discovery pulses (e.g., `co_dong_phu`) before adding `"co_duyen"` tag (every tagged non-bottleneck pulse MUST satisfy `weight <= 5` and `cooldown_seasons >= 8`).
- Verify `assets/data/world_generation.json` (`npc_builds.rich_family_upbringings`) and `assets/data/dao_do_capabilities.json` (Cap `#6` `p_step_add == 0.03`) match Q4 without modifying calibrated `gate_steps`.
- In `src/gameplay/cultivation/progression_edges.gd`, replace `clampi` in `co_duyen_limit()` with an explicit `if realm_index < 0 or realm_index >= per.size(): return 0` guard, and guard `var span: float = float(sr.purity_to) - float(sr.purity_from)` with `if span > 0.0:` inside `npc_edge_score()`.
- Ensure `GameData.load_from("res://assets/data")` produces `0` `registry.errors` and passes `gd.freeze()` cleanly.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 002: `Character.has_edge`, unified `StatSheet.build()` protagonist injection, itemized `KIND_PERK` Breakdown lines, `safe_failure_tam_ma_mult` runtime consumer, and `Talismans.apply_for_check()` cleanup (`PE-B06`).
- Story 003: Two-step `defer_perk_pick`, `commit_perk()`, `_guard()` lock, succession views (`PE-B01..PE-B03`), and `GameQuery.character()` `fate` fields.
- Story 004: Runtime `EventConditions` / `EventResolver` / `EventValidator` / `EventEngine` / `Discovery` wiring for grant-time `co_duyen_used`, new conditions, and Q1 three-channel `co_duyen_pct`.
- Story 005: `WorldBuilder` / `WorldTicker` authored `p.fates` (`PE-B05`), NPC `tho_nguyen` lifespan (`PE-B07`), consistent `db` passing (`PE-B04`), and Balance Harness macro check (`AC-PE-24`).
- Story 006: Birth/Succession Destiny Perk picker UI and Character Sheet *Fate & life* UI (`AC-PE-10a`, `AC-PE-10b`).

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `assets/data/character_edges.json`
- `assets/data/events_budgets.json`
- `assets/data/events_templates.json`
- `assets/data/world_generation.json` *(added missing `npc_builds.rich_family_upbringings: ["clan_heir", "mortal_noble"]`, preserving all M1 settlement `"market": true` entries)*
- `src/gameplay/cultivation/progression_edges.gd`
- `tests/unit/cultivation/progression_edges_config_test.gd` (new)
- `production/epics/m2-progression-edges/story-001-edges-config-hygiene-and-data-schemas.md`

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `character_edges.json` dead-key removal, externalized knobs, Q1 copy, and Q4 config verification
  - Given: Fresh `GameData.load_from("res://assets/data")` frozen via `gd.freeze()`
  - When: Inspecting `gd.file("character_edges")`, `gd.file("world_generation")`, and `gd.file("dao_do_capabilities")`
  - Then: `gd.registry.errors` is empty; `npc` has no `base_step`, `max_step`, or `intake_rank_shares`; `player.co_duyen_per_realm == [3, 3, 2, 2]`; `player.safe_failure_tam_ma_mult == 0.5`; `player.plan_herb_age_search_cap == 500.0`; `co_duyen` contains `discovery_scale == 0.5`, `discovery_mult_max == 2.0`, `detect_chance_cap == 0.99`; `thien_do_ky_duyen.desc` mentions bottleneck frequency, event weight, and secret discovery; all `8` perk IDs and all `4` `npc.gate_steps` rows match GDD verbatim; `rich_family_upbringings == ["clan_heir", "mortal_noble"]` and Cap `#6` `p_step_add == 0.03`
  - Edge cases: `DataRegistry.validate_json_value()` accepts all edited JSON trees with zero errors and post-freeze `is_read_only() == true`

- **AC-2**: `events_budgets.json` and `events_templates.json` offline *cơ duyên* pool and authoring guardrails
  - Given: Frozen `GameData` with loaded `events_budgets` and `events_templates`
  - When: Validating `co_duyen_effects`, `allowed_conditions`, the `4` bottleneck `requires_edge` templates (`co_duyen_di_dan`, `co_duyen_linh_duoc`, `co_duyen_chi_diem`, `co_duyen_ngo_dao`), and every non-bottleneck template carrying `"co_duyen"` in `tags`
  - Then: `co_duyen_effects` equals `["breakthrough_pill", "plan_herb", "talisman:pha_canh"]` (no `"insight"`); `allowed_conditions` includes `"needs_breakthrough_herb"`, `"talisman_used"`, and `"has_insight"`; the `4` bottleneck templates carry `"tags": ["co_duyen"]`, `cooldown_seasons == 2`, and weights `45 / 40 / 15 / 50`; `co_duyen_ngo_dao` gates on realm `3` and `has_insight == false`; every non-bottleneck template tagged `"co_duyen"` satisfies `kind == "pulse"`, `weight <= 5`, and `cooldown_seasons >= 8`
  - Edge cases: `co_duyen_chi_diem` `weight_mods` applies `0.5` factor when holding `pha_canh` or `talisman_used == true`, without crashing schema validation

- **AC-3**: Bounds-safe `co_duyen_limit()` and zero-span `npc_edge_score()` guard
  - Given: Loaded `GameData` and a test fixture overriding `character_edges.npc.strong_root` with `purity_from = 75, purity_to = 75` (and `purity_to = 60, purity_from = 80`)
  - When: Calling `ProgressionEdges.co_duyen_limit(gd, r)` for `r ∈ {-1, 0, 1, 2, 3, 4, 99}` and `ProgressionEdges.npc_edge_score(rec, gd)` on a root with `elements = {"hoa": 80}`
  - Then: `co_duyen_limit` returns `0, 3, 3, 2, 2, 0, 0` respectively; `npc_edge_score` returns `e_root == 0.0` with no `INF`/`NAN` or division-by-zero error
  - Edge cases: Empty `elements = {}` returns `e_root == 0.0` cleanly

---

## Test Evidence

**Story Type**: Config/Data
**Required evidence**:
- Config/Data: `tests/unit/cultivation/progression_edges_config_test.gd` — must exist and pass, plus smoke check pass (`production/qa/smoke-*.md`)

**Status**: [x] Verified 2026-12-01 (GdUnit4 on Godot 4.7.1 — `41/41` PASS, `0` errors, `0` failures, `0` orphans):
- `tests/unit/cultivation/progression_edges_config_test.gd`: `3/3` PASS (`test_ac1_character_edges_hygiene_knobs_q1_copy_and_q4_locks`, `test_ac2_events_budgets_and_templates_co_duyen_pool_and_guardrails`, `test_ac3_bounds_safe_co_duyen_limit_and_npc_edge_score_guards`)
- `tests/unit/cultivation/progression_edges_test.gd`: `10/10` PASS
- `tests/unit/events/event_data_conditions_test.gd`: `11/11` PASS (including full `EventDataValidator.validate_all()` with `0` errors / `0` warnings)
- `tests/unit/events/event_engine_runtime_test.gd`: `11/11` PASS
- `tests/unit/beasts/companion_data_lint_test.gd`: `4/4` PASS (confirms M1 `events_budgets.json` companion drops & freeze budgets intact)
- `tests/unit/session/edge_bonus_test.gd`: `2/2` PASS

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/m2-progression-edges/story-002-stat-sheet-unification-perk-curves-and-talisman-cleanup.md`, `production/epics/m2-progression-edges/story-003-two-step-perk-offer-commit-and-succession-views.md`, `production/epics/m2-progression-edges/story-004-offline-co-duyen-grant-tracking-and-three-channel-wiring.md`, `production/epics/m2-progression-edges/story-005-npc-fates-lifespan-parity-db-consistency-and-macro-check.md`
