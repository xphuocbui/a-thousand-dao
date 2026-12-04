# Story 014: UI L10n & IME Guard Unification, Guard-Test Hardening & Zero-Test Coverage Expansion

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Presentation / QA
> **Type**: Integration
> **Estimate**: M (0.5 / 1.0 / 1.5 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/localization.md`, `design/ux/hud.md`, `design/gdd/combat.md`, `design/gdd/item-database.md`, `design/gdd/dao-do.md`, `design/gdd/sects.md`
**Requirement**: `TR-l10n-001`, `TR-ui-001`, `TR-ui-002`, `TR-session-001`, `TR-config-001`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0010: String Externalization`, `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`
**ADR Decision Summary**: Completes 100% dependency-injected `Loc`/`LocaleFormat` string routing across remaining bypassed UI widgets (retiring deprecated `GameData` display calls in UI), unifies the remaining 4 ad-hoc IME guards onto `InputGuards`, completes `refresh_locale()` coverage across all `GameWindow` subclasses and open modals, closes blind spots in `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd`, and adds dedicated GdUnit4 unit/integration coverage for every zero-test and critical low-test module identified across Lanes 1–6.
**ADR Version**: `ADR-0010`: `2026-11-29`; `ADR-0005`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0012`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: LOW
**Engine Notes**: All IME checks must route through `InputGuards` (`if DisplayServer.has_feature(DisplayServer.FEATURE_IME):`, checking both `ime_get_text() != ""` and `ime_get_selection().y > 0`) so headless CI never logs engine errors (`ADR-0010` Probe #4). All `.po` translations load directly via `ResourceLoader.load() as Translation` into isolated `TranslationDomain` (`&"game_ui"`), never `OptimizedTranslation.generate()` or bare `tr()` (`ADR-0010` Probe #5). Test suites reusing `TestFixtures.cached_session()` / `cached_world()` (`DaoTestSuite`) must **never** call `gd.freeze()` on shallow clones of `TestFixtures.game_data()` (`control-manifest.md:66`).

**Control Manifest Rules (this layer)**:
- Required: Route 100% of `src/ui/` strings through dependency-injected `loc.t()`, `loc.tn()`, `loc.resolve_data()`, or `loc.fmt.*` (zero `GameData` display helpers in UI); guard IME exclusively via `InputGuards.is_ime_composing()` / `InputGuards.is_text_input_active()`; support live locale switches in `< 50 ms` (`AC-L10N-12`) with `0` `WorldDB` writes and `0` `session.rng` draws; enforce `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd` across all `src/ui/` files; free every `Node` created in UI tests (`0` orphans, exit code `0`).
- Forbidden: Never use bare `tr()`, `tr_n()`, `OptimizedTranslation`, hardcoded English/Vietnamese UI strings, post-lookup `%` concatenation, or deprecated `GameData` display helpers (`realm_label`, `format_mod`, `element_name`) in `src/ui/`; never duplicate ad-hoc `DisplayServer.ime_get_text()` checks outside `InputGuards`; never implement `_make_custom_tooltip` or built-in Godot tooltips in `src/ui/`; never call `GdUnitCmdTool.gd` directly (use `python -I tools/run-tests-balanced.py`).
- Guardrail: `Loc.t()`/`tn()` `< 0.02 ms`; live locale switch `< 50 ms` (`AC-L10N-12`); `0` test failures and `0` orphan leaks under `python -I tools/run-tests-balanced.py`.

---

## Acceptance Criteria

*From full-codebase code review findings (Lanes 1–6) against `TR-l10n-001`, `TR-ui-001`, `TR-ui-002`, `TR-session-001`, and `AGENTS.md` Testing Standards:*

- [x] **Route Remaining Bypassed UI Strings & Deprecated `GameData` Display Calls Through `Loc` / `LocaleFormat` (`TR-l10n-001`, `TR-ui-001`)**: `TurnController` (`turn_controller.gd:180-211`), `RosewoodTheme.make_element_chip()` (`rosewood_theme.gd:783-857`), `GameMenu.mode_badge()` (`game_menu.gd:387-397`), `WikiData` (`wiki_data.gd:209, 263, 309-370`), `PerkPickerOverlay` (`perk_picker_overlay.gd:176-181`), `WayGraphView` (`way_graph_view.gd:1361-1379`), and `ToastStack` (`toast_stack.gd:200-207, 306-325` — re-resolving achievement `params["name"]` on locale switch and preserving `[MISSING:...]` sentinels) route 100% through `Loc` / `LocaleFormat` with matching `.po` keys in `vi`, `zh`, and `en` (and zero calls to deprecated `gd.realm_label`, `gd.format_mod`, `gd.element_name`); `LocaleFormat.graded_z1()` (`locale_format.gd:268-295`) reads its `"k"` suffix from `locale_profiles` and guards `codes.size() >= 4` / `units.size() >= 4`; and `market_window.gd:66` moves `static var _first_use_hints_remaining` to resettable instance/session state.
- [x] **Unify 4 Ad-Hoc IME Guards onto `InputGuards` & Complete Live `refresh_locale()` Coverage (`TR-l10n-001`, `ADR-0010`)**: `dao_do_screen.gd:267-268`, `auction_house.gd:159-162, 338`, `barter_window.gd:343-346, 461`, and `market_window.gd:338-341, 393` replace duplicate `DisplayServer.has_feature(FEATURE_IME)`/`ime_get_text()` checks with `InputGuards.is_ime_composing()` / `InputGuards.is_control_text_input()` (covering `ime_get_selection().y > 0`, `CodeEdit`/`SpinBox`, and test hooks); all remaining `GameWindow` subclasses (18/21 previously missing overrides) plus open `_perk_picker` and `_mat_picker` overlays in `map_screen.gd:5642-5698` implement/trigger `refresh_locale()` cleanly within `< 50 ms` (`0` `WorldDB` writes, `0` `session.rng` draws).
- [x] **Harden Architectural Guard Tests (`TR-session-001`, `TR-ui-002`)**: `tests/integration/ui/ui_frontend_rule_test.gd:23` detects `GameSession` member access across **any** variable name (not just `\b_?session\.` — covering typed `GameSession` locals, parameters, and fields such as `s`, `sess`, `gs`), and `tests/integration/ui/ui_no_builtin_tooltips_test.gd` forbids `_make_custom_tooltip` overrides across `src/ui/`; both guards pass with `0` violations.
- [x] **Eliminate Zero-Test & Critical Low-Test Coverage Gaps Across Lanes 1–6 (`TR-sim-001`, `TR-config-001`)**: Dedicated, deterministic GdUnit4 test suites exist and pass (`0` failures, `0` orphans) for: `Narrator`, `ItemSets`, `MaterialBag`, `PillEffects`, `TreasureEffects`, `Ladder`, `SideTree`, `SideTreeView`, `CompanionMaterialPicker`, `TerrainView`, `CombatPower.duel()`, `TerminalMain`/`TerminalApp` (`--data-dir` error exit code `1` + stale `<root>/meta/<slot>.json` sidecar deletion), missing `GameSession`/`GameQuery` facade reads (`combat_engine_rules`, `default_combat_engine_rules`, `practice_fight` foe `side_skip_consumables`, `pending_blocker`, `multi_latch_stop`, `way_apply`, `dao_ways`, `provinces`), and a dedicated multi-season sect integration suite under `tests/integration/sects/`.

---

## Implementation Notes

*Estimate breakdown: Optimistic `0.5 d` / Expected `1.0 d` / Pessimistic `1.5 d` (M).*

- **UI L10n & `LocaleFormat` Details (Lane 6 + Engine):**
  - `turn_controller.gd:180-211`: replace `tr_text()` -> `HudReadouts.t_dyn()`, post-lookup `%` (`tr_text("Reminders (%d)") % lines.size()`), and fragment concatenation (`tr_text("Travel to") + " " + ...`) with parameterized `loc.t("ui.turn.reminders", {"n": lines.size()})`, `loc.t("ui.turn.travel_to", {"place": place_name})`, etc.
  - `rosewood_theme.gd:783-857`: inject optional `loc: Loc` into `make_element_chip()` so element labels and `accessibility_name` format via `loc.fmt.element_display(...)` / `loc.t(...)` instead of hardcoded `ELEMENT_HUES` strings and `"%s (%s)%s"`.
  - `game_menu.gd:387-397`: route `mode_badge()` strings (`"Continue · Luân Hồi"`, `"One Life · Nhất Sinh"`, `"[%s · Ended]"`, `"[%s · Succession]"`) through `loc.t(...)`.
  - `wiki_data.gd:209, 263, 309-370` & `perk_picker_overlay.gd:176-181`: replace `gd.realm_label`, `gd.format_mod`, `gd.element_name`, and hardcoded English sentences (`"Grade %d · %d nodes · %s"`, `"Needs %s and Trận Pháp %d..."`, `"Boon: "`, `"Cost: "`, `"Taught at: %s..."`, `"+%d purity to all owned Spiritual Roots (at birth)"`) with `Loc` / `LocaleFormat`. Also clean up `map_screen.gd:9582, 9584, 9664` `gd.format_mod` calls if touched.
  - `way_graph_view.gd:1361-1379`: format stat names and values through `loc.resolve_data()` / `loc.fmt` instead of `.replace("_", " ").capitalize()` and `"%.1f"`/`"%.2f"`.
  - `locale_format.gd:268-295`: move `"k"` in `graded_z1` (`"%dk%s"`) into `assets/data/l10n_config.json:locale_profiles` (fallback `"k"`) and guard `codes.size() >= 4` and `units.size() >= 4` before indexing `codes[0..3]` / `units[0..3]`.
  - `toast_stack.gd:200-207, 306-325`: store achievement ID alongside toast metadata so `refresh_locale()` re-resolves both `name` and `desc` from `meta_achievements`, and replace `_ui_text()`'s multi-pass `.replace()` loop with single-pass `loc.t(key, params)` preserving `[MISSING:<key>]`.
  - Add all new `.po` message keys across `assets/l10n/ui/{vi,zh,en}.po` (and verify `en_PSEUDO` expansion).
- **IME Guard Unification & `refresh_locale()`:**
  - Replace all 4 ad-hoc `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` blocks (`dao_do_screen.gd:267-268`, `auction_house.gd:159-162, 338`, `barter_window.gd:343-346, 461`, `market_window.gd:338-341, 393`) with `InputGuards.is_ime_composing()` / `InputGuards.is_control_text_input()`, matching `economy_window.gd`.
  - Audit the 18 `GameWindow` subclasses lacking `refresh_locale()` (`abode_screen`, `auction_house`, `barter_window`, `character_window`, `codex_window`, `economy_window`, `market_window`, `news_window`, `places_panel`, `province_window`, `quests_window`, `rankings_window`, `relationships_window`, `sect_window`, `succession_screen`, `talisman_screen`, `tribulation_screen`, `wiki_window` — verify exact subclass list) to ensure static headers/tabs/chrome re-localize on `refresh_locale()`, and call `refresh_locale()` on open `_perk_picker` and `_mat_picker` inside `map_screen.gd:5642-5698`.
  - Move `market_window.gd:66` `static var _first_use_hints_remaining: int = 3` to an instance variable reset in `reset_session()`.
- **Guard-Test Hardening:**
  - `tests/integration/ui/ui_frontend_rule_test.gd`: parse variable declarations (`var <name>: GameSession`, `func ...(<name>: GameSession)`, `:= GameSession`) per file and apply the allowlist regex to every discovered `GameSession`-typed identifier in that file (in addition to `\b_?session\.`).
  - `tests/integration/ui/ui_no_builtin_tooltips_test.gd`: add `\bfunc\s+_make_custom_tooltip\b` to the forbidden-pattern table across `src/ui/`.
- **Zero-Test / Low-Test Suite Specifications (Lanes 1–6):**
  - `tests/unit/narrative/narrator_test.gd`: prompt assembly, template fallback when LLM disabled/unavailable, and `EventValidator` text formatting.
  - `tests/unit/items/item_sets_test.gd`: threshold activation, multi-set stacking, cache invalidation on mutable `GameData`, and thread-safe cache lookup.
  - `tests/unit/items/material_bag_test.gd`: `_is_spendable` across `bound`/`reserved`/`consigned`/`destroyed_year`, partial stack consumption & splits.
  - `tests/unit/items/consumable_effects_test.gd`: `PillEffects` (unknown recipe, unknown `realm_scale == -1`, `reserved`/`consigned`/`destroyed_year` rejection) and `TreasureEffects` (stacked treasure qty decrement, `reserved`/`consigned` rejection, non-mutating `preview_lines()`, boundary `randf()` draws).
  - `tests/unit/cultivation/ladder_test.gd`: `level_cost` boundaries (`m <= 1`, `climb_growth == 1.0`), out-of-range realm/stage indices, `points_total`, `stage_first_level`.
  - `tests/unit/combat/combat_power_duel_test.gd` (or extend `combat_power_test.gd`): direct unit tests for `CombatPower.duel()` across element advantage, realm gap, and edge inputs.
  - `tests/unit/dao_do/side_tree_test.gd`: isolated unit coverage for `SideTree.shared_point_budget`, node unlock/refund invariants, and `KIND_ITEM`/`KIND_TECH` modifier collection.
  - `tests/integration/sects/sect_lifecycle_integration_test.gd`: multi-season sect lifecycle covering `SectPolitics` dials/wars, war deaths + estate settlement (`sync_purse` + clearing `equipped`), `SectAdmission` claims, `SectMembers.recruit_line(sect)` live dial, and `SectWorks` upkeep/orders.
  - `tests/unit/debug_terminal/terminal_hardening_test.gd` (extend): `TerminalMain.run(["--data-dir", bad_dir])` returns exit code `1` on `DataRegistry.errors` (`AC-DC-13`), and `TerminalApp._save()` deletes pre-existing `<root>/meta/<slot>.json` sidecar (`AC-SL-17`).
  - `tests/unit/session/session_reads_test.gd` (extend): add `GameQuery.combat_engine_rules()`, `default_combat_engine_rules()`, `practice_fight()` foe `side_skip_consumables` isolation, `GameSession.pending_blocker()`, `multi_latch_stop()`, `way_apply()`, `GameQuery.dao_ways()`, and `GameQuery.provinces()`.
  - `tests/unit/ui/side_tree_view_test.gd`, `companion_material_picker_test.gd`, `terrain_view_test.gd`: construct, bind, interact, `refresh_locale()`, malformed JSON / missing binary raster guards in `TerrainView.load_data()`, and `queue_free()` with `0` orphan nodes.
- **Visual/UI Run-and-Observe Note:** Because AC-1 and AC-2 modify player-observable UI strings and live locale switching, capture retained before/after or multi-locale (`vi` + `en` + `en_PSEUDO`) screenshots in `production/qa/evidence/` per `.agents/docs/run-and-observe.md` before closing the story.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Track 1 remediation stories (blocking `HudReadouts.default_loc()` `FileAccess` removal, `TooltipLayer` per-hover `GameQuery.breakdown()` & structured `steps` rendering, `OutlinerPins.from_save()` type guard, `FightScreen` tri-state AccessKit `>= 0` fix, worker-thread `Loc.t()` race in `MapScreen`, 5 `visible = false` AccessKit live regions, `BackgroundCall` / `AudioBusController` / `MusicDirector` / `TerrainView` shader fixes).
- [story-011-tr-realms-001-and-data-driven-config-cleanup.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-011-tr-realms-001-and-data-driven-config-cleanup.md): `Loc._REALM_IDS` dynamic realm loading and `TR-realms-001` cleanup.
- [story-012-worlddb-encapsulation-and-hot-path-peek-cleanup.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-012-worlddb-encapsulation-and-hot-path-peek-cleanup.md): `WorldDB.peek_record` and `WorldDB._*` encapsulation.
- [story-013-mega-file-decomposition-and-stat-sheet-unification.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-013-mega-file-decomposition-and-stat-sheet-unification.md): `StatSheet` unification, god-file decomposition, dead-code removal, and `##` doc comments.

---

## Files

*Expected code, localization, and test files:*

- `src/ui/turn/turn_controller.gd`, `src/ui/theme/rosewood_theme.gd`, `src/ui/windows/game_menu.gd`, `wiki_data.gd`, `perk_picker_overlay.gd`, `src/ui/dao_do/way_graph_view.gd`, `src/ui/hud/toast_stack.gd`, `src/ui/l10n/locale_format.gd` (modify — `Loc`/`LocaleFormat` routing & `graded_z1` bounds)
- `src/ui/dao_do/dao_do_screen.gd`, `src/ui/windows/auction_house.gd`, `barter_window.gd`, `market_window.gd` (modify — `InputGuards` IME unification & resettable `_first_use_hints_remaining`)
- `src/ui/greybox/map_screen.gd` and remaining `src/ui/windows/*.gd` `GameWindow` subclasses (modify — `refresh_locale()` coverage)
- `assets/data/l10n_config.json`, `assets/l10n/ui/vi.po`, `assets/l10n/ui/zh.po`, `assets/l10n/ui/en.po` (modify — new UI keys & `graded_z1` suffix config)
- `tests/integration/ui/ui_frontend_rule_test.gd`, `tests/integration/ui/ui_no_builtin_tooltips_test.gd` (modify — harden guard patterns)
- `tests/unit/narrative/narrator_test.gd` (new)
- `tests/unit/items/item_sets_test.gd`, `material_bag_test.gd`, `consumable_effects_test.gd` (new)
- `tests/unit/cultivation/ladder_test.gd` (new)
- `tests/unit/combat/combat_power_duel_test.gd` (new — or extend `combat_power_test.gd`)
- `tests/unit/dao_do/side_tree_test.gd` (new)
- `tests/integration/sects/sect_lifecycle_integration_test.gd` (new)
- `tests/unit/debug_terminal/terminal_hardening_test.gd`, `tests/unit/session/session_reads_test.gd` (modify — add missing terminal & facade coverage)
- `tests/unit/ui/side_tree_view_test.gd`, `companion_material_picker_test.gd`, `terrain_view_test.gd` (new)
- `tests/integration/l10n/ui_l10n_ime_refresh_test.gd` (new — end-to-end `Loc` routing, `InputGuards` IME, `LocaleFormat.graded_z1`, and `GameWindow.refresh_locale()` suite)

---

## QA Test Cases

*Written for Integration verification — automated GdUnit4 specs:*

- **AC-1**: 100% `Loc` / `LocaleFormat` routing & `graded_z1` bounds safety (`TR-l10n-001`, `TR-ui-001`)
  - Given: A `Loc` instance switched across `en`, `vi`, `zh`, and `en_PSEUDO`, plus a minimal `locale_profiles` fixture with `< 4` `codes`/`units`.
  - When: Rendering `TurnController` reminders/travel labels, `RosewoodTheme.make_element_chip()`, `GameMenu.mode_badge()`, `WikiData` entries, `PerkPickerOverlay` descriptions, `WayGraphView` stat readouts, `ToastStack` achievement toasts before/after `refresh_locale()`, and `LocaleFormat.graded_z1()`.
  - Then: Every string resolves through `Loc` (`en_PSEUDO` wraps visible labels in `««...»»` with zero `[MISSING:...]` sentinels), `ToastStack` updates both achievement title and description on locale switch, zero deprecated `GameData` display helpers are called, and `LocaleFormat.graded_z1()` handles short `codes`/`units` arrays without crashing.
  - Edge cases: `en_PSEUDO` BBCode safety; `MarketWindow` `_first_use_hints_remaining` resets cleanly on `reset_session()` without leaking across sessions.
- **AC-2**: Unified `InputGuards` IME behavior & live `refresh_locale()` across all `GameWindow` subclasses (`TR-l10n-001`, `ADR-0010`)
  - Given: `InputGuards` deterministic IME test hook reporting active composition (`ime_get_text() != ""` and separately `ime_get_selection().y > 0` with empty text), and an instantiated `MapScreen` / `WindowHost` with open `GameWindow` subclasses and `_perk_picker`/`_mat_picker`.
  - When: Sending single-letter hotkeys and `Esc` to `DaoDoScreen`, `AuctionHouse`, `BarterWindow`, and `MarketWindow` during IME composition, and switching locales live via `_on_locale_changed`.
  - Then: Single-letter hotkeys are suppressed on both text-non-empty and selection-active IME states, first `Esc` cancels/blurs input rather than closing the screen, `0` direct `DisplayServer.ime_get_text()` calls remain outside `InputGuards`, and all open `GameWindow` subclasses + modals update text in `< 50 ms` with `0` `WorldDB` writes and `0` `session.rng` draws.
  - Edge cases: Headless run where `DisplayServer.has_feature(FEATURE_IME)` is `false` produces `0` engine errors.
- **AC-3**: Hardened `ui_frontend_rule_test.gd` & `ui_no_builtin_tooltips_test.gd` guards (`TR-session-001`, `TR-ui-002`)
  - Given: Synthetic negative test snippets containing `var s: GameSession; s.db` / `func f(gs: GameSession): gs.life_over` and `func _make_custom_tooltip(for_text: String):`, alongside the real `src/ui/` tree.
  - When: Executing the matcher helpers and full-tree scans in `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd`.
  - Then: Both matchers flag the synthetic violations and report `0` violations across the real `src/ui/` tree.
  - Edge cases: Commented-out lines and strings containing `_make_custom_tooltip` do not false-positive if stripped cleanly.
- **AC-4**: Zero-test & critical low-test module coverage expansion (`TR-sim-001`, `TR-config-001`)
  - Given: Fresh deterministic fixtures via `TestFixtures` / `DaoTestSuite`.
  - When: Running all new and extended suites (`narrator_test`, `item_sets_test`, `material_bag_test`, `consumable_effects_test`, `ladder_test`, `combat_power_duel_test`, `side_tree_test`, `sect_lifecycle_integration_test`, `terminal_hardening_test`, `session_reads_test`, `side_tree_view_test`, `companion_material_picker_test`, `terrain_view_test`).
  - Then: Every suite passes with exit code `0`, `0` failures, and `0` orphan nodes; `TerminalMain.run(["--data-dir", bad_dir])` exits `1`; `TerminalApp._save()` deletes stale sidecars; and `TerrainView.load_data()` safely rejects corrupt JSON / missing rasters.
  - Edge cases: `PillEffects` with unknown recipe / `realm_scale = -1`; `TreasureEffects` on stacked items; `Ladder.level_cost` with `m <= 1` and `climb_growth == 1.0`.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Automated GdUnit4 suites: `python -I tools/run-tests-balanced.py tests/integration/ui/ui_frontend_rule_test.gd tests/integration/ui/ui_no_builtin_tooltips_test.gd tests/integration/l10n tests/integration/sects tests/unit/narrative/narrator_test.gd tests/unit/items/item_sets_test.gd tests/unit/items/material_bag_test.gd tests/unit/items/consumable_effects_test.gd tests/unit/cultivation/ladder_test.gd tests/unit/combat/combat_power_duel_test.gd tests/unit/dao_do/side_tree_test.gd tests/unit/debug_terminal/terminal_hardening_test.gd tests/unit/session/session_reads_test.gd tests/unit/ui/side_tree_view_test.gd tests/unit/ui/companion_material_picker_test.gd tests/unit/ui/terrain_view_test.gd` (exit code `0`, `0` failures, `0` orphans)
- Retained UI verification screenshots in `production/qa/evidence/` (`en` / `vi` / `en_PSEUDO` live locale switch across touched UI chrome and windows, per `.agents/docs/run-and-observe.md`)
- Parse check on all new and modified `.gd` files

**Status**: [x] Verified via Story 010 gate (`run_l10n_ci.py` pass, `crawl_ui.gd` `runtime_findings=0`, retained `en`/`vi`/`en_PSEUDO` screenshots; see `production/qa/code-review-remediation-gate.md`).

---

## Dependencies

- Depends on: Track 1 remediation stories touching `src/ui/` (`HudReadouts` `FileAccess` fix, `TooltipLayer` structured breakdowns, `TerrainView` `Control`/load hardening, `MapScreen` worker-thread `Loc` fix) and [story-011-tr-realms-001-and-data-driven-config-cleanup.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-011-tr-realms-001-and-data-driven-config-cleanup.md) (`Loc._REALM_IDS`).
- Unlocks: None (Phase 2 QA & presentation hardening milestone).
