# Story 002: Dependency-Injected `Loc` Runtime, `LocaleFormat` & BBCode-Safe `en_PSEUDO` Engine

> **Epic**: Localization & Hán-Việt Glossary (Bản Địa Hóa & Từ Điển Hán-Việt) (`m3-localization`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/localization.md` (`#34`, Phases L1–L2 — Rules 1, 5, 6, 11, 12; Formulas F1, F2, F3; `AC-L10N-01`, `AC-L10N-06`, `AC-L10N-08`, `AC-L10N-09`, `AC-L10N-15`; `L10N-B01`, `L10N-B05`, `L10N-B09`)
**Requirement**: `TR-l10n-001`, `TR-ui-001`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0010: String Externalization, Localization, and TextNorm`, `ADR-0013: StatSheet, Provider Interface, and Realm Ladder Contract`, `ADR-0012: Data-Driven Config and Worker Snapshot Contract`, `ADR-0002: Random Streams`
**ADR Decision Summary**: Implements dependency-injected `RefCounted` `Loc` (zero Autoload) loading `.po`/`.mo` catalogs directly as Godot `Translation` objects into an isolated `TranslationDomain` (strictly forbidding `OptimizedTranslation` and non-existent `TranslationPO`), lazy Tier-2 JSON sidecar overlays strictly outside `DataRegistry`/`data.bin`, profile-driven `LocaleFormat` unifying numbers, Market `#20` F5 `decompose_lt`, ordinals, calendar, `Breakdown.to_dict().steps`, and `GameData`'s `5` display helpers, plus deterministic BBCode-safe `««...»»` `en_PSEUDO`.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: HIGH risk on Godot 4.7.1 (`ADR-0010` Probe #5, `VERSION.md`): (1) `TranslationPO` does **not** exist in Godot 4.7.1 — load `.po`/`.mo` exclusively via `ResourceLoader.load(path) as Translation` (works directly with zero `.import` files); (2) **`OptimizedTranslation.generate()` is strictly forbidden** because Probe #5 proved it drops every `msgctxt` contextual entry and contextualized plural on 4.7.1; (3) use `TranslationServer.get_or_add_domain(&"game_ui")` at runtime and injectable `TranslationDomain.new()` in unit tests for zero global `TranslationServer` pollution; (4) `TranslationDomain.translate_plural()` truncates `float` counts to `int`, so `Loc.tn()` must compute `plural_index()` explicitly (`is_equal_approx(absf(float(n)), 1.0)`) and pass `1` or `2` so `1.4` selects English plural `"1.4 seasons away"`.

**Control Manifest Rules (this layer)**:
- Required: Construct `Loc` (`RefCounted`, holding `LocaleFormat` as `loc.fmt`) for dependency injection (never an Autoload); load Tier-1 `.po`/`.mo` via `ResourceLoader.load() as Translation` into an isolated `TranslationDomain`; read all locale-varying rules from `assets/data/l10n_config.json:locale_profiles`; format `Breakdown.to_dict().steps` metadata (`lo`, `hi`, `bound_kind`, `clamped_side`, `pct`, custom `step_label`) through `LocaleFormat`; run `en_PSEUDO` template transformation strictly before single-pass non-recursive `{token}` substitution.
- Forbidden: Never call `OptimizedTranslation.generate()`, reference `TranslationPO`, or register `Loc` as an Autoload; never write 2-branch locale checks (`if locale == "vi"` / `locale.begins_with("vi")`) in `src/`; never mutate `c.linh_thach` in `decompose_lt()`; never place player-facing display logic on `GameData` (keep only thin deprecated delegating wrappers during rollout); never consume `session.rng` draws in `Loc` or `LocaleFormat`.
- Guardrail: `loc.t()`/`loc.tn()` `< 0.02 ms` per string; startup `.po` load `< 15 ms`; `set_locale()` domain & lazy overlay cache swap `< 50 ms`; active `.po` `< 1.5 MB` RAM; lazy overlays `~1.5–4.0 MB` RAM.

---

## Acceptance Criteria

*From GDD `design/gdd/localization.md` (Rules 1, 5, 6, 11, 12; Formulas F1, F2, F3; `AC-L10N-01`, `AC-L10N-06`, `AC-L10N-08`, `AC-L10N-09`, `AC-L10N-15`), scoped to this story:*

- [x] **AC-1 (DI `Loc` runtime, isolated `TranslationDomain` `.po`/`.mo` loading & Formula F1 resolution — `AC-L10N-01`)**: Implement `src/ui/l10n/loc.gd` (`class_name Loc extends RefCounted`, zero Autoload) with constructor `(l10n_cfg: Dictionary, domain: TranslationDomain = null, catalog_dir: String = "res://assets/l10n/ui", overlay_root: String = "res://assets/data/l10n")`: loads `.po`/`.mo` directly via `ResourceLoader.load() as Translation` into `domain` (zero `OptimizedTranslation`, zero `TranslationPO`), clamps unsupported locales (e.g., `"fr"`) to `default_fallback_locale` (`"en"`), emits `locale_changed(new_locale: String)`, computes float-safe `plural_index()` (`plural_index("en", 0) == 1`, `plural_index("en", 1) == 0`, `plural_index("en", 1.4) == 1`, `plural_index("vi", 0/1/1.4) == 0`), performs single-pass non-recursive `{token}` substitution (`params = {"name": "{evil}"}` outputs literal `"{evil}"`), preserves `msgctxt` disambiguation, and emits deterministic `"[MISSING:<key>]"` / `"[MISSING:<ctx>|<key>]"` dev sentinels on unresolved keys with `0` `session.rng` draws and `< 0.02 ms` per lookup.
- [x] **AC-2 (Lazy Tier-2 `assets/data/l10n/<locale>/` overlay loader & `strict_missing_markers` — `AC-L10N-01`, `AC-L10N-06`)**: Implement `Loc.resolve_data(domain, record_id, field, base_rec = {}, base_locale = "vi")` backed by a lazy per-domain JSON cache reading strictly from `overlay_root/<locale>/<domain>.json` (`schema_version: 1`, never touching `DataRegistry._files` or `data.bin`), cleared and rebound on `set_locale()` in `< 50 ms`; enforce the exact 6-step Formula F1 fallback chain (`Overlay[L_eff]` → `base_rec[field + "_" + L_eff]` → `base_rec[field]` when `L_eff == base_locale` → `Overlay["en"]` → `base_rec[field]` **only when `not strict_missing_markers`** → `"[MISSING:<domain>.<id>.<field>]"`).
- [x] **AC-3 (Unified `LocaleFormat` — numbers, `short_tiers`, Market `#20` F5 `decompose_lt`, ordinals, calendar, `Breakdown` steps & relocated `GameData` helpers — `AC-L10N-08`, `AC-L10N-09`)**: Implement `src/ui/l10n/locale_format.gd` (`class_name LocaleFormat extends RefCounted`, held on `Loc` as `loc.fmt`) reading exclusively from `l10n_config.json:locale_profiles` (zero 2-branch locale switches): (a) `format_int`, `format_decimal`, `format_pct`, `format_signed`, `years_left_text`, `lifespan_text`; (b) data-driven `format_short_number` (`en` `"123k"`/`"1.2M"`, `vi` `"123N"`/`"1,2Tr"`, `zh_CN` `"12.3万"`/`"1.2亿"` at `div = 10_000`/`100_000_000`, consistent truncation toward zero on negatives: `-99,999.9 → "-99,999"`, `-100,000.9 → "-100k"`); (c) Market `#20` F5 `decompose_lt(val, mode, is_delta)` with exact lossless 4-tuple (`cuc`, `thuong`, `trung`, `ha`), zero guard (`0` never returns `""`), signed delta truncation (`-125 → "-1 Trung 25 Hạ"` / `"-1 Mid 25 Lower"`), and exact integer-tenths Z1 Compact Graded (`"0H"`, `"4,5Tr"`, `"99Tr"`, `"9,9Th"`, `"99Th"`, `"1C"`, `"1,2C"`, `"999C"`, `"1kC"` VI `<= 42 px`; `"0L"`, `"4.5M"`, `"99M"`, `"9.9H"`, `"99H"`, `"1S"`, `"1.2S"`, `"999S"`, `"1kS"` EN `<= 36 px`) without mutating `c.linh_thach`; (d) `format_ordinal` (`n <= 0 → "—"` across all locales, grouped thousands: `"1,240th"` / `"Hạng 1.240"` / `"第1,240名"`); (e) `season_name` (`posmod(idx, 4)`) and `format_date`; (f) structured `Breakdown.to_dict().steps` formatting (retiring UI `Breakdown._fmt()`); and (g) the `5` relocated `GameData` display helpers (`stat_name`, `format_mod`, `grade_name`, `element_name`, `element_display(id, context)` returning `"Fire"` tight EN / `"Fire (Hỏa)"` rich EN / `"Hỏa"` VI and retiring `"[Hỏa]"` and `"%s years %s"`, keeping thin deprecated wrappers on `GameData` for `#36` Debug Terminal & legacy tests).
- [x] **AC-4 (Deterministic BBCode-safe `««...»»` `en_PSEUDO` engine — `AC-L10N-15`)**: Implement Formula F3 `en_PSEUDO` in `Loc` (dispatched when `active_locale() == "en_PSEUDO"`): resolve the `"en"` template first, leave `""` and `"[MISSING:...]"` unchanged, partition protected spans (`{token}`, `[bbcode]`, `[[key|`, `]]`, and bare `[[key]]`) from mutable prose `M_j`, map ASCII letters in `M_j` to deterministic Vietnamese/Latin stress glyphs (`a→ậ`, `E→Ệ`, `o→ộ`, `u→ự`, `d→đ`, etc.), append `max(1, ceil(L_mut * pseudo_expansion_pct))` deterministic cycling pad chars (`"ậệộựđ "`) onto `M_last` when `L_mut > 0`, wrap in `««...»»` (`U+00AB`/`U+00BB`), and run single-pass `{token}` substitution **after** pseudo-transform so dynamic NPC/player names (e.g., `"Lâm Phong"`) stay unmangled while `[b]`, `[/b]`, `[[linh_thach|`, `]]`, and `[[tu_vi]]` remain `100%` parseable by `RichTextLabel` + `TooltipLayer`.

---

## Implementation Notes

*Derived from `ADR-0010` Decisions 1 & 3, `ADR-0013` Decision 5, and `design/gdd/localization.md` Formulas F1–F3:*

- **Exact public signatures (`ADR-0010` Key Interfaces):**
  - `Loc`: `signal locale_changed(new_locale: String)`, `var fmt: LocaleFormat`, `active_locale() -> String`, `enabled_locales(include_dev: bool = false) -> PackedStringArray`, `set_locale(locale: String) -> String`, `t(key: String, params: Dictionary = {}, ctx: String = "") -> String`, `tn(key: String, plural_key: String, n: Variant, params: Dictionary = {}, ctx: String = "") -> String`, `resolve_data(domain: String, record_id: String, field: String, base_rec: Dictionary = {}, base_locale: String = "vi") -> String`, plus stub/ready hooks for `render_quest()` and `render_chronicle()` wired in Story 005.
  - `LocaleFormat`: `format_int(n: int) -> String`, `format_decimal(x: float, decimals: int = 1) -> String`, `format_pct(x: float, decimals: int = 0, signed: bool = false) -> String`, `format_signed(x: float, decimals: int = 0) -> String`, `format_short_number(x: float) -> String`, `decompose_lt(val: float, mode: String, is_delta: bool = false) -> String`, `format_ordinal(n: int) -> String`, `season_name(season_idx: int) -> String`, `format_date(year: int, season_idx: int, compact: bool = false) -> String`, `years_left_text(age: float, lifespan: float) -> String`, `lifespan_text(age: float, lifespan: float) -> String`, `format_breakdown_step(step: Dictionary) -> Dictionary`, `stat_name(stat_id: String) -> String`, `format_mod(stat_id: String, value: float) -> String`, `grade_name(value: float) -> String`, `element_name(element_id: String) -> String`, `element_display(element_id: String, context: String = "tight_hud") -> String`.
- **Single-pass non-recursive `{token}` substitution:** Scan the template once with a regex matching `\{([A-Za-z0-9_]+)\}` and emit slices into a `PackedStringArray` rather than calling `String.replace()` in a loop, so substituting `params = {"name": "{evil}"}` can never trigger a second expansion pass.
- **Float-safe plural lookup on Godot `TranslationDomain`:** Because `TranslationDomain.translate_plural(msgid, msgid_plural, n, context)` takes `int n`, compute `var i_pl: int = plural_index(eff_locale, n)` and pass `1` if `i_pl == 0` else `2` to `translate_plural()`, while passing the formatted original `n` inside `params`.
- **Missing-key detection on `TranslationDomain`:** When a key is missing in `domain.translate()` (Godot returns `msgid` unchanged when absent), verify presence against the loaded `Translation` catalog(s) for `eff_locale` and `default_fallback_locale` so keys genuinely absent from both emit `"[MISSING:<key>]"` (or `"[MISSING:<ctx>|<key>]"`) and log a warning once per key per session rather than silently leaking dot-keys like `"ui.hud.end_turn"`.
- **`GameData` backward compatibility (`#1` OQ `#4`):** Keep thin deprecated delegating wrappers on `src/gameplay/game_data.gd` (`stat_name`, `format_mod`, `grade_name`, `element_name`, `element_label`) so `#36` Debug Terminal and existing headless gameplay unit tests remain green, while removing the hardcoded `"%s years %s"` and `"[Hỏa]"` square-bracket formats from `LocaleFormat` (`src/ui/` routes strictly through `loc.fmt`).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001: `assets/data/l10n_config.json`, `assets/data/glossary.json`, `TextNorm` W9, `lint_glossary.py`, `#33`/`#36` decoupling.
- Story 003: CJK/symbol subset fonts, `RosewoodTheme` wiring, `tie_kinds` & `24` `src/ui/` symbols, `ui_hud.json` `100 → 112` sync, `font_check.gd`.
- Story 004: Authoring full `assets/l10n/ui/vi.po` & `en.po`, migrating `~1,830` `src/ui/` call sites to `loc.t()`/`loc.tn()`, `PlayerSettings.locale` live switch, `W8`, AccessKit live region, and Vietnamese IME guards.
- Story 005: Authoring Tier-2 P0 overlays under `assets/data/l10n/<locale>/`, `DialogueVoice` 12-row register, frozen quest re-rendering (`TR-quests-001`), and `W10` chronicle keys.
- Story 006: Phase L4 P1 deep lore, `en_PSEUDO` UI visual sweep, zero-refactor `zh_TW` smoke, Windows NVDA/IME QA, and `.pck` release boot.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/ui/l10n/loc.gd`
- `src/ui/l10n/locale_format.gd`
- `src/gameplay/game_data.gd`
- `tests/unit/l10n/loc_runtime_test.gd`
- `tests/unit/l10n/locale_format_test.gd`
- `tests/unit/l10n/en_pseudo_test.gd`
- `tests/unit/crafting/refining_data_lint_test.gd`

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `Loc` isolated `TranslationDomain` `.po` loading, `msgctxt`, float plurals, sentinels, and single-pass substitution
  - Given: An isolated `TranslationDomain.new()` injected into `Loc.new(l10n_cfg, domain, fixture_po_dir, fixture_overlay_dir)` with test `.po` catalogs containing `vi` (`nplurals=1`) and `en` (`nplurals=2`) entries, `msgctxt` homographs (`"realm_layer"` vs `"tech_layer"`), and pluralized `"cal.seasons_away"`
  - When: Calling `set_locale()` with `"vi"`, `"en"`, `"fr"` (unsupported), `t()` with missing key `"ui.nonexistent.key"` and `params = {"name": "{evil}"}`, and `tn()` with `n = 0, 1, 1.4`
  - Then: `.po` loads directly as `Translation` (zero `OptimizedTranslation` usage), `"fr"` clamps to `"en"`, `msgctxt` returns distinct strings per context, `tn("en", 0/1/1.4)` selects plural/singular/plural (`"1.4 seasons away"`), `tn("vi", 0/1/1.4)` always selects index `0`, missing key returns `"[MISSING:ui.nonexistent.key]"`, `"{evil}"` is never recursively expanded, `locale_changed` fires with clamped locale, and `session.rng` draws `== 0`
  - Edge cases: Missing context-qualified key emits `"[MISSING:tech_layer|ui.nonexistent]"` and never returns `""`

- **AC-2**: Lazy Tier-2 `resolve_data()` 6-step fallback chain and `strict_missing_markers` toggle
  - Given: `Loc` pointed at a temp overlay root containing `vi/items.json`, `en/items.json`, and a dual-field `world_history` base record (`text_vi`/`text_en`)
  - When: Calling `resolve_data()` for present overlay fields, dual base fields, base-locale records, and records missing `"en"` overlay under both `strict_missing_markers = true` and `strict_missing_markers = false`, then switching locales via `set_locale()`
  - Then: Every step of the 6-step Formula F1 chain matches specification; missing `"en"` overlay returns `"[MISSING:items.herb_01.desc]"` when `strict_missing_markers == true` and returns the base Vietnamese string when `false`; switching locale clears and rebinds the lazy overlay cache in `< 50 ms`
  - Edge cases: Empty `""` overlay value falls through to the next fallback step rather than returning `""`

- **AC-3**: `LocaleFormat` numbers, ZH `short_tiers`, Market `#20` F5 `decompose_lt`, ordinals, calendar, `Breakdown`, and `GameData` helpers
  - Given: `LocaleFormat` bound to `vi`, `en`, and synthetic `zh_CN` profiles from `l10n_config.json`
  - When: Formatting `1240`, `1.5`, `123456`, `123000`, `120000000`, `-99999.9`, `-100000.9`; calling `decompose_lt()` on `0, -125, 456, 4567, 9999, 99999, 234567, 999999, 1000050, 1234567, 999999999, 1000000000`; calling `format_ordinal()` on `-3, 0, 1, 2, 3, 11, 12, 13, 21, 1240`; calling `season_name()` on `-1..4`; calling `years_left_text(64, 200)`; and calling `element_display("hoa", "tight_hud"|"rich_header")`, `format_mod("lifespan_years", 20)`, and `format_breakdown_step()`
  - Then: Every formatted string matches `AC-L10N-08` and `AC-L10N-09` verbatim (including ZH `"12.3万"`/`"1.2亿"`, consistent negative truncation `"-99,999"`/`"-100k"`, lossless `decompose_lt` 4-tuple and exact integer-tenths Z1 outputs `"9,9Th"`/`"9.9H"`/`"1kC"`/`"1kS"`, `"—"` on non-positive ordinals, `"Fire"`/`"Fire (Hỏa)"`/`"Hỏa"` with zero `"[Hỏa]"` square brackets)
  - Edge cases: `decompose_lt(0, "graded_z1")` returns `"0H"` (`vi`) / `"0L"` (`en`) and never `""`; `season_name(-1)` returns `Đông`/`Winter` and `season_name(4)` returns `Xuân`/`Spring`

- **AC-4**: BBCode-safe `««...»»` `en_PSEUDO` determinism and tag/token/name preservation
  - Given: `Loc` switched to `"en_PSEUDO"`
  - When: Resolving `"End Turn"`, `""`, `"{count}"`, and `"[b]{npc}[/b] owes [[linh_thach|spirit stones]] and [[tu_vi]]"` with `params = {"npc": "Lâm Phong", "count": "5"}`
  - Then: `"End Turn"` produces deterministic `+40%` expanded accented text inside `««...»»` (`len_mut == ceil(8 * 1.40) + 4 == 16`); `""` stays `""`; `"{count}"` becomes `"««5»»"`; `[b]`, `[/b]`, `[[linh_thach|`, `]]`, and `[[tu_vi]]` remain `100%` intact; `"Lâm Phong"` appears unmangled; repeated calls return identical output with `0` RNG draws
  - Edge cases: Missing key under `en_PSEUDO` returns `"[MISSING:...]"` unwrapped without injecting guillemets

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/l10n/loc_runtime_test.gd`, `tests/unit/l10n/locale_format_test.gd`, and `tests/unit/l10n/en_pseudo_test.gd` pass via headless GdUnit4

**Status**: [x] Verified (2026-12-02)
- `python -I tools/run-tests-balanced.py --jobs 4 tests/unit/l10n/loc_runtime_test.gd tests/unit/l10n/locale_format_test.gd tests/unit/l10n/en_pseudo_test.gd tests/unit/l10n/l10n_config_and_data_bin_test.gd tests/integration/ui/ui_frontend_rule_test.gd` — **PASS**: `15` cases across `5` units (`loc_runtime_test`: `3`, `locale_format_test`: `5`, `en_pseudo_test`: `1`, `ui_frontend_rule_test`: `2`, `l10n_config_and_data_bin_test`: `4`), `0` errors, `0` failures, `0` orphans, exit code `0`.
- Regression check: `python -I tools/run-tests-balanced.py --jobs 3 tests/unit/core/game_data_test.gd tests/unit/crafting/refining_data_lint_test.gd tests/unit/l10n/glossary_lint_test.gd` — **PASS**: `20` cases across `3` units (`glossary_lint_test` + `game_data_test`: `14`, `refining_data_lint_test`: `6`), `0` errors, `0` failures, `0` orphans, exit code `0`.

---

## Dependencies

- Depends on: `production/epics/m3-localization/story-001-l10n-config-glossary-ssot-and-text-norm-w9.md`
- Unlocks: `production/epics/m3-localization/story-003-typography-fallbacks-icon-replacement-and-font-check.md`, `production/epics/m3-localization/story-004-tier1-po-migration-live-switch-w8-and-ime-a11y.md`, `production/epics/m3-localization/story-005-tier2-p0-overlays-dialogue-register-quests-and-w10.md`
