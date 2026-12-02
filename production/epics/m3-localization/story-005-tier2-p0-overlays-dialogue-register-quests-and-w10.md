# Story 005: Tier-2 P0 Overlays, 12-Row `DialogueVoice`, Frozen Quest Re-Render (`TR-quests-001`) & Chronicle `W10`

> **Epic**: Localization & Hán-Việt Glossary (Bản Địa Hóa & Từ Điển Hán-Việt) (`m3-localization`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/localization.md` (`#34`, Phases L2–L3 — Rules 6, 7, 10; Formulas F1, F4, F6; `AC-L10N-06`, `AC-L10N-11`, `AC-L10N-13`, `AC-L10N-14`; `L10N-B02`, `L10N-B08`; Owned Warning `W10`)
**Requirement**: `TR-l10n-001`, `TR-quests-001`, `TR-save-001`, `TR-config-001`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0010: String Externalization, Localization, and TextNorm`, `ADR-0011: Save Format and WorldDB Persistence`, `ADR-0012: Data-Driven Config and Worker Snapshot Contract`, `ADR-0014: World Scale, Tick Order, and Simulation Budget`, `ADR-0002: Random Streams`
**ADR Decision Summary**: Ships 100% P0 Tier-2 lazy JSON overlays under `assets/data/l10n/{vi,en}/` (strictly excluded from `DataRegistry._files` and `data.bin`), extends `DialogueVoice` with the full 12-row multi-locale `address_table` (`vi` relational, `en` Hán-Việt `{vocative}` + natural `I`/`you`, `zh` relational schema), persists multi-stage frozen quest variant indices (`offer_variant_idx`, `stages[i].text_variant_idx`) with retained fallback strings (`TR-quests-001`), and adds `W10` `(text_key, text_params)` alongside fallback `text` on runtime `WorldTicker`/`EventResolver` `db.log_event()` calls without adding `Loc` imports to `src/gameplay/`.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: HIGH risk on Godot 4.7.1 (`ADR-0010`, `ADR-0011`, `ADR-0012`, `ADR-0014`, `VERSION.md`): (1) `JSON.parse_string()` parses integer variant indices (`offer_variant_idx`, `stages[i].text_variant_idx`) and `text_params` numeric values as `TYPE_FLOAT` on save reload — domain deserializers and `Loc.render_quest()`/`Loc.render_chronicle()` must cast integer fields explicitly to `int` and maintain `TR-save-001` JSON-normalized round-trip equality; (2) `assets/data/l10n/<locale>/*.json` must remain under the `l10n/` subdirectory so `DataRegistry.load_dir()` flat scanning keeps `data.bin` byte delta at `0`; (3) `src/gameplay/` (`QuestGenerator`, `DialogueVoice`, `WorldTicker`, `EventResolver`) must **never** import `Loc` or reference `src/ui/` (`ADR-0006` Decision 4 enforced by `ui_frontend_rule_test.gd`); (4) `WorldTicker.tick()` with `W10` `text_key`/`text_params` must stay within `<= 150 ms` mean / `<= 250 ms` p99.

**Control Manifest Rules (this layer)**:
- Required: Store bulk domain translations strictly in `assets/data/l10n/<locale>/<domain>.json` (`schema_version: 1`, excluded from `DataRegistry._files` and `data.bin`); persist frozen quest `(template_id, offer_variant_idx, stages[i].text_variant_idx, slots, params, source_fact)` plus retained pre-rendered fallback strings inside `SAVE_VERSION = 3` saves (additive, no version bump); populate optional `(text_key, text_params)` alongside retained `text` on runtime `WorldTicker`/`EventResolver` `db.log_event()` calls (`W10`); key `DialogueVoice` variant selection via `RngUtils.stable_hash(TextNorm.to_nfc(...))` (`0` `session.rng` draws); keep `src/gameplay/` free of `src/ui/` / `Loc` imports.
- Forbidden: Never rename or translate keys in `assets/data/combat_effects.json` (`474` keys) or `assets/data/ui_hud.json:fight_screen.effect_icons` (`168` mappings); never inline multi-locale fields inside top-level `assets/data/*.json` or include `assets/data/l10n/` in `data.bin`; never bump `SAVE_VERSION = 4` for additive quest/chronicle fields; never re-roll or regenerate frozen quest parameters/deadlines/rewards on reload or locale switch; never break `WorldTicker` `S1–S11` ordering or stamp every event `"news": true`.
- Guardrail: `data.bin` l10n byte delta strictly `0` bytes; `WorldTicker.tick()` `<= 150 ms` mean / `<= 250 ms` p99; lazy Tier-2 overlays `~1.5–4.0 MB` RAM and `< 50 ms` locale swap; `DialogueVoice.pick_line()` consumes `0` `session.rng` draws.

---

## Acceptance Criteria

*From GDD `design/gdd/localization.md` (Phases L2–L3 — Rules 6, 7, 10; Formulas F1, F4, F6; `AC-L10N-06`, `AC-L10N-11`, `AC-L10N-13`, `AC-L10N-14`; Owned Warning `W10`), scoped to this story:*

- [x] **AC-1 (Complete P0 Tier-2 overlays for `vi` & `en` + `0`-byte `data.bin` exclusion — `AC-L10N-06`, `AC-L10N-11`)**: Author 100% P0 Tier-2 sidecar JSON overlays (`"schema_version": 1`) under `assets/data/l10n/vi/` and `assets/data/l10n/en/` covering `cultivation_realms`, `character_attributes`, `character_stat_labels`, `character_elements`, `traits` (`151` traits), `meta_achievements` (`40` badges + `6` categories), `combat_effects` (keyed strictly by the `474` immutable canonical English keys — plus `221` `#39` Way Effects = `695` total immutable keys), core items/herbs/recipes/artifacts/talismans/formations/beasts/techniques/arts/Đạo Đồ display names & effect summaries, `events_*`, `quest_templates`, `ui_terms`, and `npc_dialogue_lines`; verify `tools/l10n/lint_strings.py` and `lint_glossary.py` report `C_data("vi", "P0") == 1.0`, `C_data("en", "P0") == 1.0`, `K_collision == 0`, `0` mutations to `combat_effects.json` / `effect_icons` keys, and strictly `0` bytes added to `DataRegistry._files` and `RatingWorkerPool._prepare()` `data.bin`.
- [x] **AC-2 (12-row multi-locale `DialogueVoice` register, localized `_default_tokens()` & sentence-boundary capitalization — `AC-L10N-13`)**: Upgrade `src/gameplay/interaction/dialogue_voice.gd` and `assets/data/l10n/{vi,en}/npc_dialogue_lines.json` (plus `zh` relational schema ready) across all `12` `address_table` rows (`hostile_or_haughty`, `master_to_disciple`, `disciple_to_master`, `dao_lu`, `ket_nghia_senior` M/F, `ket_nghia_junior` M/F, `same_sect_senior` M/F, `same_sect_junior` M/F, `same_sect_peer`, `senior` [age `59.9` vs `60.0` vs `realm_index >= 3`], `junior`, `peer`): (a) `vi` preserves relational `{you}`/`{self}` and extends `_capitalize_start()` to capitalize all accented Vietnamese vowels at string index `0` AND immediately after sentence boundaries (`". "`, `"? "`, `"! "`, fixing `npc_dialogue_lines.json:86, 97`); (b) `en` uses `address_mode = "vocative_en"` with natural `"I"`/`"you"` and all `12` Hán-Việt `{vocative}` honorifics, collapsing `{vocative_lead}` to `""` and capitalizing the next word on `hostile_or_haughty` (`0` orphan leading commas); (c) all `10` `_default_tokens()` fallbacks resolve via caller-injected localization/token map (zero hardcoded Vietnamese leaking into `en`, zero `Loc` import in `src/gameplay/`); (d) `{history}` renders via localized chronicle resolution; and (e) `variant_idx` uses `RngUtils.stable_hash(TextNorm.to_nfc(...))` (`0` `session.rng` draws, `0` unreplaced `{...}` tokens, deterministic across reloads).
- [x] **AC-3 (`TR-quests-001` multi-stage frozen quest metadata & `Loc.render_quest()` live re-render — `AC-L10N-14`)**: Update `src/gameplay/quests/quest_generator.gd` to persist `offer_variant_idx: int` and per-stage `stages[i].text_variant_idx: int` alongside existing `template_id`, immutable bound parameters (`slots`, `params`, `offerer_id`, `place_id`, `adversary_id`, `source_fact_id`, `source_fact`), and retained pre-rendered fallback strings (`name`, `stake_text`, `offer_text`, `stages[i].title`, `stages[i].text`) inside `SAVE_VERSION = 3` saves (strictly preserving `TR-save-001` JSON-normalized round-trip equality and `0` RNG changes); implement `Loc.render_quest(quest_rec, resolver)` so switching `vi ↔ en` mid-save re-renders the quest title, offer brief, stake text, every stage's title and body, and `source_fact` cleanly while bound entity IDs, deadline, stage index, and reward budgets stay bitwise identical; legacy pre-`#34` saves (raw `text` only) and retired `template_id`s render their retained fallback strings cleanly with zero crash.
- [x] **AC-4 (`W10` runtime chronicle `(text_key, text_params)` logging & `Loc.render_chronicle()` — `AC-L10N-14`, `W10`)**: Resolve **Owned Warning W10** by populating optional `text_key: String` and typed `text_params: Dictionary` alongside fallback `text` on runtime `WorldTicker` (`src/gameplay/world/world_ticker.gd`) and `EventResolver` (`src/gameplay/events/event_resolver.gd`) `db.log_event()` calls (keeping `src/gameplay/` strictly free of `Loc` imports, preserving `S1–S11` order and `<= 150 ms` mean / `<= 250 ms` p99 tick budget); implement `Loc.render_chronicle(event_rec, resolver)` resolving authored `world_history.json` events by `event.data.id` (`text_vi`/`text_en` or `assets/data/l10n/<locale>/world_history.json`), runtime `W10` events by `(text_key, text_params)`, and legacy events by `event.text` so News logs (`NewsWindow`) and `{history}` NPC dialogue re-render cleanly across mid-save `vi ↔ en` switches.

---

## Implementation Notes

*Derived from `ADR-0010` Decision 1, `ADR-0011` Decisions 2–3, `ADR-0012`, `ADR-0014`, and `design/gdd/localization.md` Rules 6, 7, 10 & Formula F4:*

- **Downward dependency boundary (`ADR-0006`):** `DialogueVoice` lives under `src/gameplay/interaction/`, which **must never** import `Loc` or reference `src/ui/` (`ui_frontend_rule_test.gd` enforces `GAMEPLAY_BANNED_NAMES`). Pass resolved locale profile fields (`address_mode`, `locale`), overlay lines/address table, localized default tokens (`dialogue.default.*`), and an optional localized `{history}` string (or resolver `Callable`) into `DialogueVoice.pick_line()` from the UI/Presentation caller (with pure fallback defaults when called headlessly in gameplay tests or `#36` Debug Terminal).
- **`QuestGenerator` variant index persistence (`TR-quests-001`):** In `src/gameplay/quests/quest_generator.gd`, record the exact selected `offer_variant_idx` (default `0`) when choosing from `tpl.offer_text[]` and `text_variant_idx` (default `0`) on each stage dict inside `frozen_plan.stages[i]` when choosing from `stage.text[]`. Do **not** alter RNG draw order or draw counts (`ADR-0002`). Cast `int(rec.get("offer_variant_idx", 0))` on load to handle Godot's JSON `TYPE_FLOAT` parsing safely.
- **Owned Warning `W10` chronicle keys:** Keep `text_params` strictly pure JSON scalars/IDs (e.g., `actor_id`, `target_id`, `place_id`, `sect_id`, `realm_index`, `year`, `season`, `amount`) — never `Object` or `RefCounted` references — so `WorldDB` save/load (`TR-save-001`) remains 100% lossless and `text_params` maps cleanly into `Loc.render_chronicle()` entity-name/realm lookups in any active locale. Retain pre-rendered `text` on every `db.log_event()` call so `#36` Debug Terminal and legacy readers keep working unchanged.
- **P0 Tier-2 overlay schema:** Every file at `assets/data/l10n/<locale>/<domain>.json` carries `{"schema_version": 1, "locale": "<locale>", "domain": "<domain>", "records": { "<stable_id>": { "<field>": "<localized_text>" } }}`. For `meta_achievements`, include localized category titles and all `40` badge `{name, desc}` records keyed by exact snake_case badge IDs. For `combat_effects`, key strictly by the `474` immutable canonical English keys.
- **Wire UI consumers:** Connect `QuestsWindow`, `NewsWindow`, `Person`/dialogue panel, `CodexWindow` (11th Achievements tab + `meta_achievements` overlay), and `TooltipLayer` entity/effect/trait tooltips to `loc.resolve_data()`, `loc.render_quest()`, and `loc.render_chronicle()`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001: `l10n_config.json`, `glossary.json`, `TextNorm` W9, `lint_glossary.py`, `#33`/`#36` decoupling.
- Story 002: `Loc`, `LocaleFormat`, and `en_PSEUDO` core runtime implementation.
- Story 003: Bundled CJK/symbol fonts, `RosewoodTheme` wiring, `tie_kinds` & `24` symbols, `ui_hud.json` `100 → 112` sync, `font_check.gd`.
- Story 004: Tier-1 `.po` catalogs, `src/ui/` `Loc.t()`/`Loc.tn()` migration, `PlayerSettings.locale` live switch, `W8`, AccessKit live region, and Vietnamese IME guards.
- Story 006: Phase L4 P1 deep lore overlays (`world_continent`, `provinces`, `items_sets`, fixed-cast biographies), `world_history.json:text_en` Tier-2 realm cleanup, `en_PSEUDO` visual sweep, zero-refactor `zh_TW` smoke, live Windows NVDA/IME QA, and `.pck` release export boot.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `assets/data/l10n/vi/*.json` (32 P0 Tier-2 overlays: `character_attributes`, `character_elements`, `character_stat_labels`, `combat_effects`, `combat_library`, `crafting_diagrams`, `crafting_formations`, `crafting_talismans`, `creatures_linh_thu`, `creatures_linh_trung`, `cultivation_realms`, `dao`, `dao_do_capabilities`, `dao_do_map`, `dao_do_side_trees`, `events_cultivation`, `events_hooks`, `events_stories`, `events_templates`, `items_artifacts`, `items_cong_phap`, `items_herbs`, `items_materials`, `items_named`, `items_recipes`, `items_treasures`, `meta_achievements`, `npc_dialogue_lines`, `quest_templates`, `traits`, `ui_terms`, `world_generation`)
- `assets/data/l10n/en/*.json` (32 matching P0 Tier-2 overlays)
- `src/ui/l10n/loc.gd`
- `src/gameplay/interaction/dialogue_voice.gd`
- `src/gameplay/quests/quest_generator.gd`
- `src/gameplay/world/world_ticker.gd`
- `src/gameplay/events/event_resolver.gd`
- `src/ui/windows/news_window.gd`
- `src/ui/windows/codex_window.gd`
- `src/ui/windows/character_window.gd`
- `src/ui/windows/quests_window.gd`
- `src/ui/tooltip/tooltip_layer.gd`
- `tools/l10n/lint_strings.py`
- `tests/unit/l10n/dialogue_voice_multi_locale_test.gd`
- `tests/integration/l10n/frozen_quest_and_w10_chronicle_switch_test.gd`
- `tests/integration/l10n/tier2_p0_overlays_and_data_bin_test.gd`

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: Complete P0 Tier-2 overlays, `combat_effects` key immutability, and `0`-byte `data.bin` exclusion
  - Given: Populated P0 sidecar files under `assets/data/l10n/vi/` and `assets/data/l10n/en/` (including `meta_achievements`, `traits`, `combat_effects`, `quest_templates`, `npc_dialogue_lines`, `ui_terms`, core items/techniques/realms/stats/elements)
  - When: Running `tools/l10n/lint_strings.py`, `tools/l10n/lint_glossary.py`, `DataRegistry.load_dir("res://assets/data")`, and `RatingWorkerPool._prepare()`
  - Then: `C_data("vi", "P0") == 1.0`, `C_data("en", "P0") == 1.0`, `K_collision == 0`, all `474` `combat_effects.json` keys and `168` `effect_icons` keys are unchanged, `DataRegistry.files()` contains `0` `l10n/` entries, and `data.bin` byte delta is strictly `0`
  - Edge cases: `meta_achievements.json` overlay resolves all `40` badge names/descriptions and `6` category titles in both `vi` and `en` with `0` missing sentinels

- **AC-2**: 12-row `DialogueVoice` register across `vi`, `en`, and synthetic `zh_TW`, localized `_default_tokens()`, and mid-string capitalization
  - Given: `DialogueVoice.pick_line()` executed for all `12` `address_table` rows (including `hostile_or_haughty`, `ket_nghia_senior` M/F, `ket_nghia_junior` M/F, `same_sect_peer`, `same_sect_senior` M/F, `senior` age `59.9` vs `60.0` vs `realm_index = 3`, `junior`, `peer`)
  - When: Generating replies in `vi`, `en`, and synthetic `zh_TW` with identical seed/season, including lines with mid-string `". {you}"` and `{history}`
  - Then: `vi` capitalizes accented vowels at index `0` and after `". "`/`"? "`/`"! "` (`"... tìm tại hạ. Đạo hữu muốn hỏi..."`); `en` uses natural `I`/`you` + all `12` Hán-Việt `{vocative}` honorifics and `0` orphan commas on `hostile_or_haughty`; `_default_tokens()` leaks `0` Vietnamese strings into `en`; `{history}` reflects active locale; `0` unreplaced `{...}` tokens exist; `variant_idx` is identical on repeat with `0` `session.rng` draws
  - Edge cases: Empty variant array `|V| == 0` returns localized quiet-nod fallback in the active locale (never hardcoded Vietnamese in `en`)

- **AC-3**: `TR-quests-001` multi-stage frozen quest re-rendering and legacy/retired-template fallback
  - Given: (a) A `#34`-era save created in `"en"` containing an active multi-stage bound quest (`template_id`, `offer_variant_idx`, per-stage `stages[i].text_variant_idx`, `slots`, `params`, `source_fact` with `data.id`); and (b) a legacy pre-`#34` save (raw `text` only) and a fixture save referencing a retired `template_id`
  - When: Saving/reloading (`TR-save-001` round-trip) and switching live `"en" → "vi" → "en"` via `Loc.render_quest()`
  - Then: Save/load round-trip is JSON-normalized equal with `0` RNG drift; quest title, offer brief, stake text, every stage's title/body, and `source_fact` re-render cleanly in `"vi"` and back to `"en"` while bound IDs, deadline, stage index, and reward budgets remain bitwise identical; legacy and retired-template saves render retained fallback strings cleanly with `0` errors
  - Edge cases: Out-of-bounds `offer_variant_idx` / `text_variant_idx` clamps safely or falls back to retained strings without crashing

- **AC-4**: `W10` runtime chronicle `(text_key, text_params)` re-rendering in News and `{history}` dialogue
  - Given: A seeded `GameSession` running seasons through `WorldTicker.tick()` and `EventResolver` that log runtime `db.log_event()` entries alongside authored `world_history.json` events (`event.data.id`)
  - When: Inspecting logged `WorldDB` event records, saving/reloading, and rendering both News logs and `{history}` dialogue across `"en" → "vi" → "en"` switches
  - Then: Runtime chronicle events carry `text_key`, pure-JSON `text_params`, and fallback `text`; authored history events resolve via `event.data.id`; both News logs and `{history}` re-render cleanly across `vi ↔ en` switches; `ui_frontend_rule_test.gd` confirms `0` `src/ui/` or `Loc` references in `src/gameplay/`; `WorldTicker.tick()` shows negligible overhead within budget
  - Edge cases: Legacy chronicle event with only raw `text` (no `text_key` and no `data.id`) renders `event.text` verbatim in both locales

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/unit/l10n/dialogue_voice_multi_locale_test.gd`, `tests/integration/l10n/frozen_quest_and_w10_chronicle_switch_test.gd`, and `tests/integration/l10n/tier2_p0_overlays_and_data_bin_test.gd` pass via headless GdUnit4 + `ui_frontend_rule_test.gd` passes

**Status**: [x] Passed (2026-12-02)
- Required 5-suite GdUnit4 run (`python -I tools/run-tests-balanced.py --jobs 4`): **PASS — 20/20 cases across 5 suites, 0 errors, 0 failures, 0 orphans, exit 0** (`wall 119.6s`):
  - `tests/unit/l10n/dialogue_voice_multi_locale_test.gd`: 4/4 passed
  - `tests/integration/l10n/frozen_quest_and_w10_chronicle_switch_test.gd`: 2/2 passed
  - `tests/integration/l10n/tier2_p0_overlays_and_data_bin_test.gd`: 3/3 passed (`data.bin` byte delta `= 0`, all 695 `combat_effects` + 168 `effect_icons` + 151 `traits` + 40 badges / 6 categories verified, lazy locale swap `< 50 ms`)
  - `tests/integration/ui/ui_frontend_rule_test.gd`: 2/2 passed (`0` `src/ui/` or `Loc` violations in `src/gameplay/`)
  - `tests/unit/session/save_load_hardening_test.gd`: 9/9 passed
- Additional regression suites passed (`0` errors, `0` failures, `0` orphans): `tests/unit/interaction/interaction_data_voice_test.gd`, `tests/unit/l10n/l10n_config_and_data_bin_test.gd` (4/4), `tests/unit/l10n/loc_runtime_test.gd` (3/3), `tests/integration/l10n/live_locale_switch_and_w8_test.gd` (6/6), `tests/unit/l10n/en_pseudo_test.gd` (1/1), `tests/unit/l10n/locale_format_test.gd` (5/5), `tests/unit/l10n/font_stack_and_symbols_test.gd` (6/6), `tests/integration/l10n/ime_and_accesskit_guards_test.gd` (4/4), `tests/unit/ui/ui_tooltip_chain_test.gd` & `tests/integration/ui/ui_no_builtin_tooltips_test.gd` (16/16), `tests/unit/quests/quest_rules_validator_test.gd`, `tests/unit/quests/quest_lifecycle_endings_test.gd`, `tests/unit/quests/quest_reactions_outcomes_test.gd`, `tests/integration/quests/quest_session_dialogue_test.gd` (7/7), `tests/unit/codex/codex_ui_test.gd`, `tests/unit/ui/ui_quests_news_event_test.gd`, `tests/unit/ui/ui_tooltip_layer_test.gd`.
- Linters:
  - `python -I tools/l10n/lint_strings.py`: **EXIT 0** (`ok=True C_ui(vi)=1.0000 C_ui(en)=1.0000 C_data(vi,P0)=1.0000 C_data(en,P0)=1.0000 required_p0=4929 violations=0`).
  - `python -I tools/l10n/lint_glossary.py --po-dir <empty>`: **EXIT 0** (`OK: K_collision = 0`, all 64 Tier-2 overlays + 695 `combat_effects` + 168 `effect_icons` key immutability clean). Note: full-repo `lint_glossary.py` currently flags 1 out-of-scope C4 violation in `assets/l10n/ui/vi.po:9854` (`ui.way.facet.root`: `'Khởi nguyên'`) from concurrent `m3-way-004` work (untouched per strict file scope).

---

## Dependencies

- Depends on: `production/epics/m3-localization/story-002-loc-runtime-locale-format-and-pseudo-loc.md`, `production/epics/m3-localization/story-004-tier1-po-migration-live-switch-w8-and-ime-a11y.md`
- Unlocks: `production/epics/m3-localization/story-006-phase-l4-p1-lore-pseudo-loc-sweep-and-release-qa.md`
