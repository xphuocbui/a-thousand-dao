# Story 003: Reload-Safe Two-Step Perk Offer/Commit, Succession Views & `GameQuery` Fate Contract

> **Epic**: Progression Edges (Thiên Mệnh & Cơ Duyên) (`m2-progression-edges`)
> **Status**: Done
> **Layer**: Core
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/progression-edges.md` (`#11`, Rules 4, 8d, Formula F1, `PE-B01`, `PE-B02`, `PE-B03`, `AC-PE-06`, `AC-PE-07`, `AC-PE-08`)
**Requirement**: `TR-session-001`, `TR-save-001`, `TR-save-002`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0006: GameSession Facade and Frontend Rule`, `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0002: Random Streams`
**ADR Decision Summary**: Exposes reload-safe two-step birth/succession perk picking (`defer_perk_pick`, `pending_perk_offer`, `commit_perk()`) strictly through `GameSession` and pure-peek `GameQuery` deep copies (`pending_blocker()` precedence `life_over -> perk_pick -> event -> mercy -> none`), persists `pending_perk_offer` / `pending_perk_context` with pre-mutation state-tuple validation under `SAVE_VERSION = 3`, and draws all perk offers deterministically once from the passed `session.rng`.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Plain `RefCounted` GDScript (`GameSession`, `GameQuery`, `KarmicRules`, `ProgressionEdges`, `TurnController`) with `Dictionary.duplicate(true)` / `Array.duplicate(true)` deep-copy semantics empirically verified on Godot 4.7.1 (`ADR-0006` / `ADR-0011` Probe #1); `ADR-0006` threading risk is MEDIUM for `BackgroundCall` off-thread execution of `commit_perk()`, handled by single-job isolation (`TurnController.resolving` checked first).

**Control Manifest Rules (this layer)**:
- Required: Mark `commit_perk()` `## Action.` and keep `pending_blocker()`, `succession_options()`, `GameQuery.succession_view()`, and `GameQuery.character()` 100% pure-peek (`to_dict()` and `session.rng` identical before/after, returning deep copies via `duplicate(true)`, `ADR-0006`); draw birth/succession perk offers once from `session.rng` (`ADR-0002`) and persist verbatim in `to_dict()`/`load_dict()` with pre-mutation tuple validation (`ADR-0011`); enforce `TurnController.gate()` blocking while `pending_blocker().kind == "perk_pick"`.
- Forbidden: Never re-roll `pending_perk_offer` on reload; never allow any `_guard(true)` or `_guard(false)` mutating action (including refining/talisman/companion helpers) to bypass `not pending_perk_offer.is_empty()`; never mutate `WorldDB` or `rng` inside `GameQuery` or `pending_blocker()`; never break one-step `defer_perk_pick == false` default for existing headless tests and `autoplay.gd`.
- Guardrail: `commit_perk()` synchronous Turn-1 build-change panel stays `<= 200 ms` (`ADR-0003`); `GameQuery` reads return deep copies in `< 5 ms` with `0` `WorldDB` mutations (`ADR-0006`).

---

## Acceptance Criteria

*From GDD `design/gdd/progression-edges.md` (Rules 4, 8d, F1, `PE-B01..PE-B03`, `AC-PE-06..AC-PE-08`), scoped to this story:*

- [x] **AC-1 (Opt-in `defer_perk_pick` two-step birth flow, unconditional `_guard()` lock, & backwards-compatible default — `PE-B01`, `AC-PE-06`)**: `ProgressionEdges.roll_perk_choices(gd, rng, birth_mode: String = "thien_dinh")` returns `3` distinct perk IDs for `"thien_dinh"` and all `8` perk IDs for `"tu_dinh"`; when `GameSession.new_game(seed, spec)` runs with `edge == true`, `spec.perk == ""`, and `defer_perk_pick: true`, it populates `pending_perk_offer` once from `session.rng`, sets `pending_perk_context = "birth"`, and leaves `player.perks == []`; `GameSession._guard(needs_time)` unconditionally checks `not pending_perk_offer.is_empty()` **before** `if needs_time` (alongside specialized crafting/talisman/companion action guards) so **both** `_guard(true)` actions (`cultivate`, `explore`, `travel`, `breakthrough`) **and** `_guard(false)` mutating actions (`tree_allocate`, `plant`, `equip`, `use_item`, `buy`) refuse with `{"ok": false, "reason": "perk_pick_waiting", "lines": ["Choose your Destiny Perk (Thiên mệnh) first."]}` while read-only `GameQuery` inspection remains open; `pending_blocker()` enforces strict precedence `life_over -> perk_pick -> event -> mercy -> none`, and `TurnController.button_label()` returns `"Choose Destiny Perk"` while `TurnController.gate()` blocks End Turn; when `defer_perk_pick` is omitted (`false`) or an explicit valid `spec.perk` is passed, `new_game()` applies `1` perk immediately with `pending_perk_offer == []` (preserving `AC-PE-01` and `autoplay.gd`).
- [x] **AC-2 (`GameSession.commit_perk()` execution, rating refresh, achievement parity, & `SAVE_VERSION = 3` reload safety — `PE-B01`, `PE-B02`, `AC-PE-06`)**: `GameSession.commit_perk(perk_id: String) -> Dictionary` validates `db != null and player != null and not life_over`, `not pending_perk_offer.is_empty()`, and `pending_perk_offer.has(perk_id)` directly (bypassing `_guard`, refusing unknown/unoffered IDs or empty offers with `ok == false` and zero mutation), applies `ProgressionEdges.apply_birth(player, gd, perk_id)`, clears `pending_perk_offer = []` and `pending_perk_context = ""`, refreshes ratings via `_sync_and_rate()` and (when `ratings_on()` is true) `_start_ratings()`, invokes `_codex_note_player_variants()`, logs the chosen perk, calls `_check_achievements()` returning `{"ok": true, "perk_id": perk_id, "newly_earned_achievements": newly_earned, "lines": [...]}` and unlocks actions (`pending_blocker().kind == "none"`); saving and reloading via `to_dict()` / `load_dict()` while a pick is pending restores the exact same `pending_perk_offer` and `pending_perk_context` with zero reroll, and `load_dict()` refuses pre-mutation any save with non-empty `pending_perk_offer` when `life_over == true` or `playthrough_status != "active"`.
- [x] **AC-3 (Continue-mode succession `3 + perk_extra` two-step offer/commit — `PE-B02`, `AC-PE-07`)**: When `GameSession.succeed_heir(heir_id, opts)` or `succeed_rebirth(opts)` runs without a valid pre-selected `opts.perk` and with `defer_perk_pick: true`, it rolls `offered_perks = KarmicRules.roll_successor_perks(gd, rng, target.perks, perk_extra, birth_mode)` (yielding `min(unheld, 3 + perk_extra)` distinct unheld IDs excluding perks the heir already owned, or all unheld IDs in `"tu_dinh"`), skips picking cleanly (`pending_perk_offer == []`) when `unheld == 0`, otherwise persists `pending_perk_offer` and `pending_perk_context` (`"heir"` or `"rebirth"`) across save/load until `commit_perk(chosen_id)` applies the player's actual chosen perk; reborn successors still receive `2` starting *Phá Cảnh Phù* and heir successors still receive `0`.
- [x] **AC-4 (Succession view `perks`/`unheld_perks`/`total_perks`/`pending_perk_offer` & `GameQuery.character()` `fate` contract — `PE-B03`, `AC-PE-08`, `AC-PE-10a` backend)**: `KarmicRules.heir_candidates()` emits `"perks": Array(rec.get("perks", [])).duplicate()` and `"unheld_perks": KarmicRules.unheld_perks(gd, Array(rec.get("perks", []))).size()` on every heir row; `GameSession.succession_options()` and `GameQuery.succession_view()` emit `"total_perks": ProgressionEdges.perks(gd).size()`, `"unheld_perks": ProgressionEdges.perks(gd).size()`, and `"pending_perk_offer": pending_perk_offer.duplicate()` (all pure-peek deep copies with `0` `WorldDB`/`rng` mutations); and `GameQuery.character()` extends its `fate` dictionary with `edge_on: bool`, `gate_bonus_pp: float` (active protagonist gate bonus for `c.realm_index`, `0.0` at `r == 4` or NPC/`edge == false`), `co_duyen_left: int` (`maxi(0, limit - used)`, `0` at `r == 4` or NPC/`edge == false`), and `co_duyen_limit: int` (`0` at `r == 4` or NPC/`edge == false`).

---

## Implementation Notes

*Derived from `ADR-0006`, `ADR-0011`, `ADR-0002`, and `design/gdd/progression-edges.md` Rules 4 & 8d:*

- **Existing M0 scaffolding already in place**: `game_session.gd` already declares `pending_perk_offer: Array = []`, `pending_perk_context: String = ""`, `pending_blocker()` `"perk_pick"` branch, `to_dict()` serialization, and `load_dict()` pre-mutation tuple validation; `src/ui/turn/turn_controller.gd` already has `"perk_pick"` branches in `button_label()` and `gate()`. Verify and harden those paths rather than duplicating them (confirm `pending_blocker()` checks `life_over` / ended state precedence before `perk_pick` if needed, and confirm `TurnController.button_label()` returns exact `"Choose Destiny Perk"`).
- **`src/gameplay/cultivation/progression_edges.gd`**: Update `roll_perk_choices(gd: GameData, rng: RandomNumberGenerator, birth_mode: String = "thien_dinh") -> Array`: when `birth_mode == "tu_dinh"`, return all `perks(gd)` IDs (preserving stable catalogue order, consuming `0` RNG draws); otherwise return `RngUtils.shuffled(rng, perks(gd)).slice(0, n).map(...)`.
- **`src/gameplay/session/game_session.gd`**:
  - In `_guard(needs_time)`: add `if not pending_perk_offer.is_empty(): return {"ok": false, "reason": "perk_pick_waiting", "lines": ["Choose your Destiny Perk (Thiên mệnh) first."]}` immediately after the `life_over` / `STATUS_ENDED` check and **before** `if needs_time`. Audit `_guard_refining_event()`, `_guard_talisman_action()`, and `_guard_companion_action()` to ensure every mutating session action enforces the same `"perk_pick_waiting"` refusal.
  - In `new_game()`, `succeed_heir()`, and `succeed_rebirth()`: inspect `bool(spec_or_opts.get("defer_perk_pick", false))`; when `true` and no explicit valid `perk` is passed (and `edge == true`), populate `pending_perk_offer` and `pending_perk_context` (`"birth"`, `"heir"`, `"rebirth"`) and return without applying a perk (or clear to `[]`/`""` if `offered.is_empty()`). When `defer_perk_pick` is omitted/`false`, retain exact existing immediate assignment.
  - Add `## Action.` `func commit_perk(perk_id: String) -> Dictionary:` performing direct active-life & offer validation, `ProgressionEdges.apply_birth(player, gd, perk_id)`, clearing `pending_perk_offer` / `pending_perk_context`, calling `_sync_and_rate()` (and `_start_ratings()` if `ratings_on()`), `_codex_note_player_variants()`, `_log(...)`, and `_check_achievements()`, returning `{"ok": true, "perk_id": perk_id, "newly_earned_achievements": newly_earned, "lines": lines}`.
  - Update `succession_options()` to include `"total_perks"`, `"unheld_perks"`, and `"pending_perk_offer"`.
- **`src/gameplay/meta/karmic_rules.gd`**: In `heir_candidates()`, emit `"perks"` (deep copy) and `"unheld_perks"` (count from `KarmicRules.unheld_perks(gd, perks)`) on every candidate row.
- **`src/gameplay/session/game_query.gd`**:
  - Forward `total_perks`, `unheld_perks`, `pending_perk_offer`, and per-heir `perks`/`unheld_perks` cleanly as deep copies in `succession_view()`.
  - In `character()` (`fate` block), add `edge_on`, `gate_bonus_pp`, `co_duyen_left`, and `co_duyen_limit` strictly for the protagonist when `is_player and session.edge` (all `0` / `false` for NPCs, `edge == false`, or `realm_index >= 4`).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001: JSON schema updates and `co_duyen_limit()` bounds fix.
- Story 002: `Character.has_edge`, unified `StatSheet.build()`, itemized `KIND_PERK` Breakdown, and `Talismans` cleanup.
- Story 004: Offline *cơ duyên* grant-time tracking and Q1 three-channel `co_duyen_pct` wiring.
- Story 005: NPC authored `p.fates`, NPC `tho_nguyen` lifespan, consistent `db` passing, and Balance Harness macro check.
- Story 006: `GameMenu`, `SuccessionScreen`, `MapScreen._on_load_done()`, and `CharacterWindow` UI screens consuming these backend APIs.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/cultivation/progression_edges.gd`
- `src/gameplay/meta/karmic_rules.gd`
- `src/gameplay/session/game_session.gd`
- `src/gameplay/session/game_query.gd`
- `src/ui/turn/turn_controller.gd`
- `tests/integration/cultivation/progression_edges_perk_pick_test.gd` (new)
- `production/epics/m2-progression-edges/story-003-two-step-perk-offer-commit-and-succession-views.md`

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: Two-step `defer_perk_pick` birth flow, unconditional `_guard()` lock, `TurnController` routing, and one-step default
  - Given: Fresh `GameSession` instances run with `new_game(seed, spec)` under (a) `defer_perk_pick: true, birth_mode: "thien_dinh"`, (b) `defer_perk_pick: true, birth_mode: "tu_dinh"`, and (c) default `defer_perk_pick` omitted
  - When: Inspecting `pending_perk_offer`, `player.perks`, `pending_blocker()`, `TurnController.button_label()` / `gate()`, and calling both timed (`cultivate(1)`) and zero-time mutating actions (`tree_allocate`, `plant`, refining/talisman actions)
  - Then: (a) has `3` distinct IDs, (b) has all `8` IDs, `player.perks` is empty in both; every timed and zero-time mutating action refuses with `reason == "perk_pick_waiting"` while `GameQuery` reads succeed with zero mutation; `pending_blocker().kind == "perk_pick"`, `TurnController.button_label() == "Choose Destiny Perk"`, and `TurnController.gate().ok == false`; (c) immediately grants `1` perk with `pending_perk_offer == []`
  - Edge cases: `edge: false` with `defer_perk_pick: true` leaves `pending_perk_offer == []` and `player.perks == []`

- **AC-2**: `commit_perk()`, ratings & achievement parity, and reload-safe `SAVE_VERSION = 3` persistence
  - Given: Active session with pending `birth` offer `[p0, p1, p2]`
  - When: (1) saving via `to_dict()` and loading into a fresh `GameSession` via `load_dict()`; (2) calling `commit_perk("invalid_id")` and `commit_perk(unoffered_id)`; (3) calling `commit_perk(p1)`; (4) passing a tampered save dict with non-empty `pending_perk_offer` + `life_over: true` (and separately `playthrough_status: "ended"`) to `load_dict()`
  - Then: (1) Reload restores exact `[p0, p1, p2]` and `pending_perk_context == "birth"` with zero reroll; (2) invalid/unoffered commits return `ok == false` leaving `pending_perk_offer` and `player.perks` untouched; (3) `commit_perk(p1)` applies `p1`, clears `pending_perk_offer`, refreshes ratings, returns `"newly_earned_achievements"` array, and sets `pending_blocker().kind == "none"`; (4) tampered saves are refused pre-mutation with zero state change
  - Edge cases: Calling `commit_perk(p1)` a second time after clearing returns `ok == false` cleanly

- **AC-3**: Continue-mode heir & rebirth two-step `3 + perk_extra` choice and `unheld == 0` skip
  - Given: Continue-mode death with `5` Karma, an eligible heir already holding `["dao_cot"]` (`unheld == 7`), and a synthetic heir holding all `8` perks (`unheld == 0`)
  - When: Calling `succeed_heir(heir_id, {"perk_extra": 2, "defer_perk_pick": true})`, reloading via `to_dict()`/`load_dict()`, and calling `commit_perk(offered[3])`; repeating for `succeed_rebirth({"perk_extra": 3, "defer_perk_pick": true})`; and calling `succeed_heir` on the `8`-perk heir
  - Then: Heir gets `5` distinct unheld offers (never containing `"dao_cot"`), reload preserves exact `5` offers, `commit_perk(offered[3])` grants `offered[3]` (not `offered[0]`), heir gets `0` starting *Phá Cảnh Phù*; rebirth gets `6` offers and `2` starting *Phá Cảnh Phù*; `8`-perk heir skips cleanly with `pending_perk_offer == []`
  - Edge cases: Passing explicit `opts.perk` alongside `defer_perk_pick: true` applies immediately in one step

- **AC-4**: `PE-B03` succession view fields and `GameQuery.character()` `fate` pure-peek contract
  - Given: Continue-mode death with an heir holding `["dao_cot"]`, plus active protagonist sessions at QR (`r = 0`, `co_duyen_used[0] = 1`), DT (`r = 4`), `edge = false`, and an NPC target
  - When: Calling `KarmicRules.heir_candidates`, `GameSession.succession_options`, `GameQuery.succession_view`, and `GameQuery.character()` (comparing `to_dict()` and `rng.state` before/after)
  - Then: Heir row emits `perks == ["dao_cot"]` and `unheld_perks == 7`; root succession view emits `total_perks == 8`, `unheld_perks == 8`, and `pending_perk_offer`; QR protagonist `fate` emits `edge_on == true`, `gate_bonus_pp == 18.0`, `co_duyen_left == 2`, `co_duyen_limit == 3`; DT protagonist emits `gate_bonus_pp == 0.0`, `co_duyen_left == 0`, `co_duyen_limit == 0`; NPC and `edge == false` emit `edge_on == false` and all zeros; all reads are byte-identical side-effect-free copies
  - Edge cases: Mutating returned `GameQuery` dictionaries never mutates `session.pending_perk_offer` or `WorldDB`

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/cultivation/progression_edges_perk_pick_test.gd` — must exist and pass

**Status**: [x] Passing (`65/65` test cases across `7` headless GdUnit4 suites, `0` errors, `0` failures, `0` orphans, exit code `0` on `2026-12-01`)
- `tests/integration/cultivation/progression_edges_perk_pick_test.gd`: `4/4` PASS (`0` errors, `0` failures, `0` orphans)
- `tests/unit/cultivation/progression_edges_stat_sheet_test.gd`: `11/11` PASS (`0` errors, `0` failures, `0` orphans)
- `tests/unit/cultivation/progression_edges_test.gd`: `10/10` PASS (`0` errors, `0` failures, `0` orphans)
- `tests/unit/session/session_reads_test.gd`: `23/23` PASS (`0` errors, `0` failures, `0` orphans)
- `tests/unit/session/save_load_hardening_test.gd`: `9/9` PASS (`0` errors, `0` failures, `0` orphans)
- `tests/integration/meta/achievements_session_integration_test.gd`: `6/6` PASS (`0` errors, `0` failures, `0` orphans)
- `tests/integration/ui/ui_frontend_rule_test.gd`: `2/2` PASS (`0` errors, `0` failures, `0` orphans)

---

## Dependencies

- Depends on: `production/epics/m2-progression-edges/story-001-edges-config-hygiene-and-data-schemas.md`, `production/epics/m2-progression-edges/story-002-stat-sheet-unification-perk-curves-and-talisman-cleanup.md`
- Unlocks: `production/epics/m2-progression-edges/story-006-birth-succession-perk-picker-and-fate-sheet-ui.md`
