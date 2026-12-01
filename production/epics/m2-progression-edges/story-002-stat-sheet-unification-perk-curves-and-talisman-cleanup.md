# Story 002: `StatSheet` Protagonist Unification, Itemized `KIND_PERK` Breakdown, Perk Curves & Talisman Cleanup

> **Epic**: Progression Edges (Thiên Mệnh & Cơ Duyên) (`m2-progression-edges`)
> **Status**: Done
> **Layer**: Core
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/progression-edges.md` (`#11`, Rules 3, 5, 8, Formulas F1–F2, `PE-B06`, `AC-PE-09`, `AC-PE-11`, `AC-PE-17`)
**Requirement**: `TR-stats-001`, `TR-modifiers-001`, `TR-realms-001`, `TR-sim-001`, `TR-save-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0011: Save Format & WorldDB Persistence`
**ADR Decision Summary**: `StatSheet.build()` is the single unidirectional Core stat hub executing `ProgressionEdges.add_protagonist_mods` directly in Phase 2 (zero duplicate injection on `GameSession.sheet()`), itemizing every `KIND_PERK` source separately in `CultivationRules.breakthrough_chance()`'s structured `Breakdown`, guarding gate-indexed arrays against `Ladder` bounds, and persisting additive `Character.has_edge` and deep-copied `co_duyen_used` cleanly under `SAVE_VERSION = 3`.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Pure `RefCounted` GDScript (`StatSheet`, `Breakdown`, `Character`, `CultivationRules`, `ProgressionEdges`, `Talismans`); `Dictionary.duplicate(true)` / `Array.duplicate(true)` deep-copy semantics are empirically verified on Godot 4.7.1 (`ADR-0013` / `ADR-0011` Probe #1). Use explicit static types in hot loops and guard negative array indices (`c.realm_index >= 0 and c.realm_index < by_gate.size()`) so GDScript never wraps negative indices to the end of `by_gate`.

**Control Manifest Rules (this layer)**:
- Required: Route `ProgressionEdges.add_perk_mods` and `add_protagonist_mods` strictly through `StatSheet.build()` Phase 2; itemize each `KIND_PERK` source separately in `CultivationRules.breakthrough_chance()`'s `Breakdown` (unpolluted labels); partition `breakthrough_chance` into `tree_breakthrough()`, `other_breakthrough()`, and `perk_breakthrough()`; read `safe_failure_tam_ma_mult` from frozen `GameData`; keep `co_duyen_used` deep-copied in `GameSession.to_dict()`.
- Forbidden: Never cache `StatSheet` on `Character`; never inject `pha_canh` into `StatSheet` via `Talismans.apply_for_check(..., "breakthrough", ...)` (`PE-B06`); never wrap negative `realm_index` into `breakthrough_bonus_by_gate`; never let `dan_tam`'s `pill_effect_pct` alter breakthrough pill odds; never hardcode realm counts or `0.5` `safe_failure_tam_ma_mult`.
- Guardrail: `StatSheet.build()` completes in `< 0.5 ms` per character (`0` persistent RAM per NPC, `ADR-0013`).

---

## Acceptance Criteria

*From GDD `design/gdd/progression-edges.md` (Rules 3, 5, 8, F1–F2, `PE-B06`, `AC-PE-09`, `AC-PE-11`, `AC-PE-17`), scoped to this story:*

- [x] **AC-1 (Persisted `Character.has_edge` & Unified `StatSheet.build()` Phase 2 — `AC-PE-09`)**: `Character` adds persisted `has_edge: bool = false` (defaulting to `false` for all NPCs and pre-Phase-B1 character records; explicitly set `player.has_edge = edge` in `GameSession.new_game()`, `succeed_heir()`, `succeed_rebirth()`, and backward-compatible `load_dict()` fallback when `"has_edge"` is absent from `player` record); `StatSheet.build(c, gd, db, tree, ...)` executes `ProgressionEdges.add_protagonist_mods(c, gd, sheet)` directly in Phase 2 whenever `c.has_edge` (or an explicit optional `edge_override` parameter) is `true`, and `GameSession.sheet()` calls `StatSheet.build()` with zero duplicate protagonist injection; `ProgressionEdges.add_protagonist_mods()` guards `c.realm_index >= 0 and c.realm_index < by_gate.size()`, producing identical `perk_breakthrough()` (`+12 + +18 = 30.0` for QR protagonist with `dao_cot`) from direct `StatSheet.build()` and `GameSession.sheet()`, and adding `0` protagonist bonus when `has_edge == false`, `r == 4`, or `r < 0`; after `succeed_heir()` (starting from an NPC with `has_edge == false`) or `succeed_rebirth()`, `player.has_edge == true` immediately emits the active gate bonus.
- [x] **AC-2 (Itemized `KIND_PERK` `Breakdown` lines in `CultivationRules.breakthrough_chance()` — `AC-PE-09`)**: On pill breakthrough attempts (`pill_rank >= 0`), `CultivationRules.breakthrough_chance()` iterates `sheet.sources("breakthrough_chance")` filtered to `m.kind == StatSheet.KIND_PERK` and emits one separate `Breakdown` line per source (`b.add(str(m.source), float(m.value) / 100.0)` — e.g., `"Thiên mệnh: Đạo Cốt Thiên Sinh" (+0.12)` and `"Thiên mệnh: nhân vật chính" (+0.18)`), both outside `q_extras_ceiling_pp` and multiplied by `gate_factor[r]` at Gates `2–3` (matching Formula F2 example: `0.4525` at Gate `0` and `0.0872` at Gate `2`); on bare attempts (`pill_rank < 0`), `KIND_PERK` lines and `τ_used` are skipped cleanly.
- [x] **AC-3 (Retire `Talismans.apply_for_check` `"breakthrough"` path, `p_keep` `talisman_used` lock, & `co_duyen_used` deep-copy isolation — `PE-B06`, `AC-PE-11`)**: `Talismans.apply_for_check(..., "breakthrough", ...)` no longer accepts `"breakthrough"`, returns `[]`, and adds `0` modifiers to `StatSheet` (making `GameSession.breakthrough()` + `CultivationRules.breakthrough_chance(..., talisman: bool)` the sole *Phá Cảnh Phù* runtime path); when a player uses *Phá Cảnh Phù* on a pill attempt and `Talismans.keeps_talisman()` returns `true`, the item quantity stays unchanged AND `player.talisman_used` is still set to `true` (blocking a second *Phá Cảnh Phù* use in the same realm step until advancing to `r + 1`); and mutating `session.co_duyen_used[0] = 99` after `var snap := session.to_dict()` leaves `snap.co_duyen_used` untouched.
- [x] **AC-4 (Exact Perk Curves & Externalized `safe_failure_tam_ma_mult` — `AC-PE-17`)**: Verified against live curves: (1) `to_truyen_linh_dien` grants `+1` uncapped integer `field_plots` (stacking with base `3` and Cave Abode field works) and curves `+40` `herb_growth_pct` to `10 × ln(5) = 16.094` (`±0.01`); (2) `dan_tam` divides raw alchemy failure by `1.15` and multiplies `PillEffects.consume()` potency by `1.25` while leaving breakthrough pill `pill_chance` untouched; (3) `tho_nguyen` multiplies `CultivationRules.lifespan()` by `1.20`; and (4) `CultivationRules.resolve_attempt()` reads `character_edges.json:player.safe_failure_tam_ma_mult` (default `0.5`) so overriding it from `0.5` to `0.25` changes `bat_diet_dao_tam` failed heart-demon gain from `7.5` to `3.75` while keeping `tu_vi_lost == 0.0` (and still allowing Qi Deviation death if accumulated `tam_ma >= backlash_death_tam_ma_threshold`).

---

## Implementation Notes

*Derived from `ADR-0013`, `ADR-0012`, `ADR-0011`, and `design/gdd/progression-edges.md` Rules 3, 5, 8:*

- **`src/gameplay/character/character.gd`**: Add `var has_edge: bool = false`, include `"has_edge": has_edge` in `to_dict()`, and restore `c.has_edge = bool(d.get("has_edge", false))` in `from_dict()`.
- **`src/gameplay/cultivation/progression_edges.gd`**: In `add_protagonist_mods(c, gd, sheet)`, tighten the bounds check to `if c.realm_index >= 0 and c.realm_index < by_gate.size() and float(by_gate[c.realm_index]) != 0.0:`.
- **`src/gameplay/character/stat_sheet.gd`**: In `StatSheet.build(c, gd, db, tree, ...)` Phase 2 right after `ProgressionEdges.add_perk_mods(c, gd, s)`, invoke `if c.has_edge: ProgressionEdges.add_protagonist_mods(c, gd, s)` (supporting an optional `edge_override: Variant = null` parameter only if callers need explicit override in tests). Remove the duplicate `if edge: ProgressionEdges.add_protagonist_mods(player, gd, sh)` call from `GameSession.sheet()`.
- **`src/gameplay/session/game_session.gd`**: Set `player.has_edge = edge` in `new_game()`, `succeed_heir()`, `succeed_rebirth()`, and in `load_dict()` fallback whenever the loaded `player` record lacks `"has_edge"` (setting `player.has_edge = edge` for backward compatibility with pre-Phase-B1 `SAVE_VERSION = 3` saves). Ensure `to_dict()` preserves `co_duyen_used.duplicate(true)` (regression-tested in `AC-3`).
- **`src/gameplay/cultivation/cultivation_rules.gd`**:
  - In `breakthrough_chance()`, replace the single summed `"Thiên mệnh"` line (`sheet.perk_breakthrough()`) with an itemized loop over `sheet.sources("breakthrough_chance")` emitting `b.add(str(m.source), float(m.value) / 100.0)` for every entry with `int(m.kind) == StatSheet.KIND_PERK` (and non-zero value).
  - In `resolve_attempt()`, replace hardcoded `0.5` on `safe_failure` heart-demon gain with `float(ProgressionEdges.config(gd).get("player", {}).get("safe_failure_tam_ma_mult", 0.5))`.
- **`src/gameplay/crafting/talismans.gd`**: Remove `"breakthrough"` from `Talismans.apply_for_check()` (`want` accepts `"combat"` or `"evade"` only, returning `[]` for `"breakthrough"`). Verify `GameSession.breakthrough()` sets `player.talisman_used = true` unconditionally whenever `use_talisman` activates *Phá Cảnh Phù* on a pill attempt, even when `Talismans.keeps_talisman()` preserves the inventory item.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001: JSON schema edits (`character_edges.json`, `events_budgets.json`, `events_templates.json`) and `co_duyen_limit()` bounds fix.
- Story 003: Two-step `defer_perk_pick`, `pending_perk_offer`, `commit_perk()`, `_guard()` lock, succession views (`PE-B01..PE-B03`), and `GameQuery.character()` `fate` fields.
- Story 004: Offline *cơ duyên* grant-time tracking and Q1 three-channel `co_duyen_pct` wiring.
- Story 005: NPC authored `p.fates` (`PE-B05`), NPC `tho_nguyen` lifespan (`PE-B07`), consistent `db` passing (`PE-B04`), and Balance Harness check.
- Story 006: Character Sheet *Fate & life* UI and Breakthrough Preview UI display.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/character/character.gd` *(persisted `has_edge: bool = false`, `to_dict()`, `validate_dict()`, `from_dict()`)*
- `src/gameplay/character/stat_sheet.gd` *(unified Phase 2 `ProgressionEdges.add_protagonist_mods()` in `build()` + optional `edge_override` + `build_numeric()` parity)*
- `src/gameplay/cultivation/progression_edges.gd` *(bounds-safe `c.realm_index >= 0 and c.realm_index < by_gate.size()` + null/dict `.get()` guard in `add_protagonist_mods()`)*
- `src/gameplay/cultivation/cultivation_rules.gd` *(itemized per-source `KIND_PERK` Breakdown lines in `breakthrough_chance()`; externalized `safe_failure_tam_ma_mult` from frozen `character_edges.json` in `resolve_attempt()`)*
- `src/gameplay/session/game_session.gd` *(`player.has_edge = edge` in `new_game()`, `succeed_heir()`, `succeed_rebirth()`, pre-Phase-B1 `load_dict()` fallback; removed duplicate protagonist injection in `sheet()`; verified `co_duyen_used.duplicate(true)` and `p_keep` `talisman_used` lock)*
- `src/gameplay/crafting/talismans.gd` *(verified already retired `apply_for_check()` returning `[]` with 0 mods from `m1-tl-006`; no edits required)*
- `tests/unit/cultivation/progression_edges_stat_sheet_test.gd` *(new — 11 unit tests covering AC-1 through AC-4)*
- `tests/unit/cultivation/progression_edges_test.gd` *(regression compatibility verified — 10/10 passing, no edits required)*

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: Persisted `Character.has_edge`, unified `StatSheet.build()`, and heir/rebirth `has_edge` parity
  - Given: A Qi Refining (`r = 0`) protagonist (`has_edge = true`, perk `dao_cot`), a `has_edge = false` character, an `r = 4` protagonist, an `r = -1` test fixture, and a Continue-mode heir who started as an NPC (`has_edge = false`)
  - When: Calling `StatSheet.build(player, gd, db, tree)` directly vs. `GameSession.sheet()`, persisting/reloading via `to_dict()`/`load_dict()` (including a pre-Phase-B1 save dict lacking `player.has_edge`), and executing `succeed_heir()` / `succeed_rebirth()`
  - Then: Direct `StatSheet.build()` and `GameSession.sheet()` return identical `perk_breakthrough() == 30.0`; `has_edge == false`, `r == 4`, and `r == -1` add `0.0` protagonist bonus; `succeed_heir()` and `succeed_rebirth()` set `player.has_edge == true` immediately; pre-Phase-B1 save fallback restores `player.has_edge == session.edge`
  - Edge cases: `r = -1` does NOT wrap to `by_gate[-1]` (`+4 pp`)

- **AC-2**: Itemized `KIND_PERK` Breakdown lines in `CultivationRules.breakthrough_chance()`
  - Given: Protagonist (`has_edge = true`, `dao_cot`) at Gate `0` (`pill_chance = 0.04`, `extras = 0.0625`, `gate_factor = 1.0`, `talisman = true`) and Gate `2` (`gate_factor = 0.32`, `extras = 0.0825`, `talisman = true`), plus a bare attempt (`pill_rank = -1`)
  - When: Evaluating `CultivationRules.breakthrough_chance()` and inspecting `Breakdown.to_dict().steps`
  - Then: Pill attempts emit two separate `KIND_PERK` lines — `"Thiên mệnh: Đạo Cốt Thiên Sinh"` (`+0.12`) and `"Thiên mệnh: nhân vật chính"` (`+0.18` at Gate `0`, `+0.02` at Gate `2`) — both outside `q_extras_ceiling_pp`, matching `0.4525` at Gate `0` and `0.0872` at Gate `2`; bare attempt omits both `KIND_PERK` lines and `Phá Cảnh Phù`
  - Edge cases: Heir stacking both `dao_cot` and `co_ngoc_tan_hon` plus protagonist bonus emits three distinct `KIND_PERK` lines

- **AC-3**: Retired `Talismans.apply_for_check("breakthrough")`, `p_keep` `talisman_used` lock, and `co_duyen_used` deep copy
  - Given: Character holding `pha_canh`; a bottleneck pill attempt where `keeps_talisman` is triggered (e.g., high `talisman_keep_pct` / fixed seed); and an active `GameSession` with `co_duyen_used = {0: 1}`
  - When: Calling `Talismans.apply_for_check(..., "breakthrough", ...)`, executing a kept-talisman pill breakthrough attempt followed by a second attempt in the same realm, and mutating `session.co_duyen_used[0] = 99` after `var snap = session.to_dict()`
  - Then: `apply_for_check(..., "breakthrough", ...)` returns `[]` with `0` mods added; kept `pha_canh` retains inventory `qty` AND sets `player.talisman_used == true` blocking a second talisman bonus in realm `0`; `snap.co_duyen_used[0]` remains `1`
  - Edge cases: Bare attempt or `use_talisman = false` leaves `pha_canh` quantity unchanged and `talisman_used == false`

- **AC-4**: Exact perk curves and externalized `safe_failure_tam_ma_mult`
  - Given: Separate players holding `to_truyen_linh_dien`, `dan_tam`, `tho_nguyen`, and `bat_diet_dao_tam` (tested under default `safe_failure_tam_ma_mult = 0.5` and test override `0.25`)
  - When: Evaluating `field_plots`, curved `herb_growth_pct`, alchemy fail divider (`D = 1.15`), `PillEffects.consume()` potency vs. breakthrough pill odds, `CultivationRules.lifespan()`, and `CultivationRules.resolve_attempt()` on forced failure
  - Then: `field_plots` increases by `+1` uncapped; `herb_growth_pct` curves `+40` to `16.094 ± 0.01`; `dan_tam` divides alchemy failure by `1.15`, scales consumable pill potency by `1.25`, and leaves breakthrough `pill_chance` unchanged; `tho_nguyen` multiplies lifespan by `1.20`; `bat_diet_dao_tam` yields `tu_vi_lost == 0.0` and raw heart demon `7.5` at `0.5` vs. `3.75` at `0.25`
  - Edge cases: `safe_failure_tam_ma_mult = 0.0` yields `0.0` heart demon gain; pre-existing high `tam_ma` reaching `backlash_death_tam_ma_threshold = 90` still triggers Qi Deviation death

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/cultivation/progression_edges_stat_sheet_test.gd` — must exist and pass

**Status**: [x] Verified passing (2026-12-01, headless GdUnit4 on Godot 4.7.1, 0 errors, 0 failures, 0 orphans, exit code 0)
- `tests/unit/cultivation/progression_edges_stat_sheet_test.gd`: **11/11 PASSED** (`AC-1..AC-4`)
- `tests/unit/cultivation/progression_edges_test.gd`: **10/10 PASSED**
- `tests/unit/session/edge_bonus_test.gd`: **2/2 PASSED**
- `tests/unit/cultivation/cultivation_rules_test.gd`: **33/33 PASSED**
- `tests/integration/crafting/talisman_utilities_integration_test.gd` (`m1-tl-006`): **8/8 PASSED**
- `tests/unit/session/save_load_hardening_test.gd`: **9/9 PASSED**
- `tests/integration/meta/achievements_session_integration_test.gd`: **6/6 PASSED**
- **Total**: **79/79 PASSED** (0 errors, 0 failures, 0 orphans)

---

## Dependencies

- Depends on: `production/epics/m2-progression-edges/story-001-edges-config-hygiene-and-data-schemas.md`
- Unlocks: `production/epics/m2-progression-edges/story-003-two-step-perk-offer-commit-and-succession-views.md`, `production/epics/m2-progression-edges/story-004-offline-co-duyen-grant-tracking-and-three-channel-wiring.md`, `production/epics/m2-progression-edges/story-006-birth-succession-perk-picker-and-fate-sheet-ui.md`
