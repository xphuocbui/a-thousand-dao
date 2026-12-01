# Story 001: `l10n_config.json`, `glossary.json` SSOT, `TextNorm` W9 CJK Slot Safety & Dev-Tool Decoupling

> **Epic**: Localization & Hán-Việt Glossary (Bản Địa Hóa & Từ Điển Hán-Việt) (`m3-localization`)
> **Status**: Done
> **Layer**: Foundation
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/localization.md` (`#34`, Phase L1 — Rules 1, 3, 4, 6, 8, 9, 13; Formulas F5, F6; `AC-L10N-01`, `AC-L10N-04`, `AC-L10N-05`, `AC-L10N-06`, `AC-L10N-07`; `L10N-B01`, `L10N-B02`, `L10N-B06`, `L10N-B07`, `L10N-B10`; Owned Warning `W9`)
**Requirement**: `TR-l10n-001`, `TR-config-001`, `TR-save-004`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0010: String Externalization, Localization, and TextNorm`, `ADR-0012: Data-Driven Config and Worker Snapshot Contract`, `ADR-0011: Save Format and WorldDB Persistence`, `ADR-0002: Random Streams`
**ADR Decision Summary**: Establishes `assets/data/l10n_config.json` (single `enabled_locales` SSOT + `locale_profiles`) and `assets/data/glossary.json` (5-tier Hán-Việt taxonomy + 10 collision guards) inside frozen `DataRegistry`/`GameData` while guaranteeing `0`-byte exclusion of `assets/data/l10n/` from `data.bin`, extends pure-Foundation `TextNorm.safe_slot_stem()` with deterministic `W9` short-hash disambiguation for CJK/non-ASCII stems, and decouples dev-only `#33` Balance Harness and `#36` Debug Terminal from prose scraping.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: HIGH risk on Godot 4.7.1 (`ADR-0010`, `ADR-0012` Probes #2–#3, `VERSION.md`): (1) `JSON.parse_string()` parses all JSON numbers as `TYPE_FLOAT`, so `schema_version` and integer fields in `l10n_config.json` and `glossary.json` must satisfy `DataRegistry.is_json_int()`; (2) `DataRegistry.freeze()` walks `_files` recursively in post-order because `make_read_only()` is shallow on 4.7.1; (3) `DataRegistry.load_dir()` must remain strictly flat top-level (`DirAccess.get_files_at()`) so `assets/data/l10n/` subdirectories contribute `0` bytes to `_files` and `data.bin`; (4) `TextNorm` must use `RngUtils.stable_hash()` (32-bit FNV-1a over UTF-8 NFC, never Godot's `hash()`) and consume `0` `session.rng` draws.

**Control Manifest Rules (this layer)**:
- Required: Keep `src/core/text_norm.gd` (`TextNorm`) stateless Foundation `RefCounted` with zero gameplay, `WorldDB`, `GameData`, or UI imports; route all `assets/data/*.json` reads through `DataRegistry`/`GameData` (`schema_version >= 1`, recursive post-order freeze, `validate_json_value()` pure-JSON guard); enforce `max_bytes >= 16` and truncate/trim strictly before checking the 22 Windows DOS reserved device names in `TextNorm.safe_slot_stem()`; keep `#36` Debug Terminal and `#33` Balance Harness unlocalized.
- Forbidden: Never traverse subdirectories of `assets/data/` in `DataRegistry` or allow `assets/data/l10n/` into `_files` or `data.bin`; never rename or translate keys in `assets/data/combat_effects.json` (`474` keys) or `assets/data/ui_hud.json:fight_screen.effect_icons` (`168` mappings); never duplicate a static `options` array in `assets/data/ui_windows.json:settings.locale`; never use Godot's `hash()` or `session.rng` for deterministic slot-stem disambiguation; never ship a C++/GDExtension ICU wrapper for UTF-8 NFC.
- Guardrail: `DataRegistry.load_dir()` + recursive `freeze()` `< 5 ms`; `TextNorm.to_nfc()` / `TextNorm.fold()` `< 0.05 ms` per query; `data.bin` l10n byte delta strictly `0` bytes (`~16.55 MB` budget preserved).

---

## Acceptance Criteria

*From GDD `design/gdd/localization.md` (Phase L1 — Rules 1, 3, 4, 6, 8, 9, 13; Formulas F5–F6; `AC-L10N-01`, `AC-L10N-04`, `AC-L10N-05`, `AC-L10N-06`, `AC-L10N-07`; Owned Warning `W9`), scoped to this story:*

- [x] **AC-1 (`l10n_config.json` SSOT, `ui_windows.json:settings.locale` & `0`-byte `data.bin` exclusion — `AC-L10N-01`, `AC-L10N-06`)**: Author `assets/data/l10n_config.json` (`"schema_version": 1`) as the single SSOT defining `enabled_locales: ["vi", "en"]`, `default_fallback_locale: "en"`, `strict_missing_markers`, `expansion_budget_pct: 0.40`, `pseudo_expansion_pct: 0.40`, `typography` (`min_diacritic_line_height_ratio: 1.35`, `max_diacritic_line_height_ratio: 1.55`), `ci_gates`, and complete `locale_profiles` for `vi`, `en`, `zh_CN`, and `zh_TW` (`native_name`, `sep_thou`, `sep_dec`, `short_tiers` including `10^4`/`10^8` for `zh_CN`/`zh_TW`, `lt_units_full`, `lt_units_z1`, `ordinal_mode`, `seasons`, `address_mode`, `supported_tokens`, `nplurals`, `has_parenthetical_gloss`); add `"locale": {"default": "en"}` (strictly zero static `options` array) to `assets/data/ui_windows.json:settings`; verify `GameData.load_from("res://assets/data")` + `gd.freeze()` loads `l10n_config` and `glossary` with `0` errors while populated fixture files under `assets/data/l10n/vi/` and `assets/data/l10n/en/` add strictly `0` entries to `DataRegistry.files()` and `0` bytes to `RatingWorkerPool._prepare()` `data.bin`.
- [x] **AC-2 (`glossary.json` 5-tier SSOT, `C1–C10` collision fixes & `tools/l10n/` glossary CI linter — `AC-L10N-05`)**: Author `assets/data/glossary.json` (`"schema_version": 1`) documenting the 5-tier taxonomy (`Tier 1a`, `1b`, `2`, `3`, `4`, `5`) with Title Case `en` + lowercase `en_prose_case`, `vi`, `zh_cn`, `zh_tw`, `han_tu`, `en_rich_format`, `forbidden_aliases`, `exemptions` (`Luyện khí phòng`, `Khởi Nguyên` notable, `Sealed Meridian`), and Wiki fields; implement `tools/l10n/sync_glossary.py` and `tools/l10n/lint_glossary.py` validating `schema_version >= 1` (`l10n_config.json`, `glossary.json`, `ui_terms.json`, `combat_effects.json`), `[[key|shown]]`/`[[key]]` cross-links in `ui_terms.json`, all `10` collision rules (`C1–C10`, permitting valid Vietnamese `"tu vi"` while rejecting `"huyet"` / `"linh luc"` / `"canh gioi"` / `"tho nguyen"`), and exact key immutability of all `474` `combat_effects.json` keys and `168` `ui_hud.json:fight_screen.effect_icons` keys; fix live baseline collision defects in `assets/data/character_stat_labels.json` (`"refining_success"`, all `5` unaccented `"linh luc"` keys `leech_linh_luc_pct`/`linh_luc_on_crit_pct`/`linh_luc_on_hit_pct`/`linh_luc_regen_inc_pct`/`linh_luc_regen_pct`, and raw talent IDs), `src/gameplay/crafting/refinery.gd:85` (`Khí Đạo` / `Way of Artifacts`), and `src/ui/greybox/map_screen.gd` (`--event-fixture` `"Kim Đan"` → `"Kết Đan"`).
- [x] **AC-3 (`TextNorm.safe_slot_stem()` `W9` CJK short-hash disambiguation & `AC-L10N-04` invariants — `W9`, `AC-L10N-04`)**: Update `src/core/text_norm.gd` (`TextNorm.safe_slot_stem(raw, max_bytes = 64)`) to resolve **Owned Warning W9**: whenever `raw` contains non-ASCII characters (e.g., CJK `"林风"` vs `"张无忌"`) whose folded ASCII alnum extraction is empty (which would otherwise collapse every CJK slot name to `"save"`), deterministically derive an 8-hex-char FNV-1a short hash suffix over `to_nfc(raw)` (`"save_<8hex>"`, `<= maxi(16, max_bytes)` UTF-8 bytes, `0` `session.rng` draws) so distinct CJK/non-ASCII slot names produce distinct, deterministic, cross-platform safe stems; preserve `"save"` fallback for empty/ASCII-punctuation/control-only inputs (`""`, `"..."`, `"\u0000\u007F"`) and preserve all existing `AC-L10N-04` guarantees (`to_nfc()` on all `132` Vietnamese vowels, `fold()`, truncate-before-`RESERVED` `"slot_con"`..`"slot_lpt9"`, `"WorldDB"` banned in `tests/integration/ui/ui_frontend_rule_test.gd`).
- [x] **AC-4 (Dev-only `#33` `autoplay.gd` & `#36` Debug Terminal decoupling — `AC-L10N-07`, `L10N-B10`)**: Keep `#36` Debug Terminal (`src/debug_terminal/`) and `#33` Balance Harness (`tools/balance/`) permanently unlocalized dev surfaces while fixing the three baseline fragility defects: (a) return structured numeric `chance` in `GameSession.breakthrough()` result dict and update `tools/balance/autoplay.gd` to record `out.chance` directly (eliminating `"Roll ... vs ...%."` prose scraping); (b) refactor `src/debug_terminal/terminal_app.gd` `_style()` away from hardcoded mixed Vietnamese/English substring checks (`"THÀNH CÔNG"`, `"Breakthrough failed"`, `"Bình cảnh!"`, `"Tẩu hỏa"`, `"  [tin đồn]"`) onto structured line kind/tag metadata; and (c) fix `src/debug_terminal/terminal_views.gd` stale `"not yet the world you play in"` continent copy.

---

## Implementation Notes

*Derived from `ADR-0010`, `ADR-0012`, `ADR-0011`, and `design/gdd/localization.md` Phase L1:*

- **Current codebase baseline audit:** `src/core/text_norm.gd` (`TextNorm.to_nfc()`, `fold()`, `safe_slot_stem()`) already landed in M0 (`m0-save-load`), all `src/ui/` `WorldDB.fold()` leaks are already migrated (`0` matches in `src/ui/`), `"WorldDB"` is already in `ui_frontend_rule_test.gd` `BANNED_NAMES`, and `assets/data/ui_terms.json` & `assets/data/combat_effects.json` already carry `"schema_version": 1`. Do **not** rewrite working NFC/fold tables — extend `TextNorm._safe_slot_stem_with_cap()` cleanly for **W9** (non-ASCII collapse guard using pure-GDScript 32-bit FNV-1a over `to_nfc(raw).to_utf8_buffer()`, keeping `TextNorm` strictly free of external imports) and add unit tests verifying both existing `AC-L10N-04` cases and `W9` CJK non-collision.
- **`l10n_config.json` schema:** Include `"schema_version": 1`, `"default_fallback_locale": "en"`, `"enabled_locales": ["vi", "en"]`, `"strict_missing_markers": true`, `"expansion_budget_pct": 0.40`, `"pseudo_expansion_pct": 0.40`, `"typography": {"min_diacritic_line_height_ratio": 1.35, "max_diacritic_line_height_ratio": 1.55}`, `"ci_gates": {"min_ui_coverage_alpha": 1.0, "min_data_p0_coverage_alpha": 1.0, "min_data_p1_coverage_launch": 1.0}`, and `"locale_profiles"` with complete rows for `"vi"`, `"en"`, `"zh_CN"`, and `"zh_TW"` matching Formula F2 and Formula F4 exactly (`short_tiers` sorted descending by `min`, `div = 10000` / `100000000` for ZH).
- **`tools/l10n/lint_glossary.py` & `sync_glossary.py`:** Use `python -I` compatible standard-library Python 3 (UTF-8 NFC everywhere). `lint_glossary.py` must accept a `--fixture` or test-mode path so automated tests can run synthetic negative fixtures injecting one violation of each rule `C1–C10` and assert each rule ID is reported. Honor `glossary.json:exemptions` strictly (`Luyện khí phòng`, `Khởi Nguyên` notable, `Sealed Meridian`).
- **Key immutability check:** Record the baseline key counts/sets of `assets/data/combat_effects.json` (`474` keys) and `assets/data/ui_hud.json:fight_screen.effect_icons` (`168` keys) in `lint_glossary.py` (or verify against canonical English ASCII keys) so no future localization pass mutates combat or icon keys.
- **No `Loc` imports in gameplay:** `GameSession.breakthrough()` only adds a numeric `chance: float` field to its returned result dictionary; `src/gameplay/` never imports `Loc`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 002: `src/ui/l10n/loc.gd` (`Loc`), `src/ui/l10n/locale_format.gd` (`LocaleFormat`), lazy Tier-2 overlay loader, and `en_PSEUDO` engine.
- Story 003: Bundled OFL CJK/symbol subset fonts, `RosewoodTheme` italic/fallback/line-spacing wiring, `tie_kinds` & `24` `src/ui/` symbol/emoji replacement, `ui_hud.json` `100 → 112` sync, and extended `font_check.gd`.
- Story 004: Tier-1 `assets/l10n/ui/*.po` catalogs, 100% `Loc.t()`/`Loc.tn()` `src/ui/` migration, `tools/l10n/lint_strings.py`, `PlayerSettings.locale` live switching, `W8` typed `meta/<slot>.json`, AccessKit live region, and Vietnamese IME guards.
- Story 005: Tier-2 P0 domain overlays under `assets/data/l10n/<locale>/`, 12-row `DialogueVoice`, frozen quest variant indices (`TR-quests-001`), and `W10` runtime chronicle `(text_key, text_params)`.
- Story 006: Phase L4 P1 deep lore, `world_history.json:text_en` Tier-2 realm cleanup, `en_PSEUDO` visual sweep, zero-refactor `zh_TW` smoke, Windows NVDA/IME QA, and `.pck` release export verification.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `assets/data/l10n_config.json` (new)
- `assets/data/glossary.json` (new)
- `assets/data/ui_windows.json`
- `assets/data/character_stat_labels.json`
- `src/core/text_norm.gd`
- `src/gameplay/session/game_session.gd`
- `src/ui/greybox/map_screen.gd`
- `src/debug_terminal/terminal_app.gd`
- `tools/l10n/sync_glossary.py` (new)
- `tools/l10n/lint_glossary.py` (new)
- `tests/unit/core/text_norm_test.gd`
- `tests/unit/l10n/l10n_config_and_data_bin_test.gd` (new)
- `tests/unit/l10n/glossary_lint_test.gd` (new)

*(Verified already clean in baseline prior to this story: `src/gameplay/crafting/refinery.gd` already uses `Khí Đạo`, `src/debug_terminal/terminal_views.gd` already removed `"not yet the world you play in"`, and `tools/balance/autoplay.gd` already reads `out["chance"]` via `resolve_breakthrough_odds()`.)*

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `l10n_config.json` frozen load, `ui_windows.json:settings.locale` SSOT, and `0`-byte `data.bin` exclusion
  - Given: Fresh `GameData.load_from("res://assets/data")` + `gd.freeze()` with temporary fixture files placed under `assets/data/l10n/vi/` and `assets/data/l10n/en/`
  - When: Inspecting `gd.file("l10n_config")`, `gd.file("ui_windows").settings.locale`, `gd.registry.files()`, and `RatingWorkerPool` serialized `data.bin` bytes with vs. without the `assets/data/l10n/` fixtures
  - Then: `gd.registry.errors.is_empty()`, `l10n_config.schema_version == 1`, `enabled_locales == ["vi", "en"]`, `locale_profiles` has valid rows for `vi`, `en`, `zh_CN`, `zh_TW` (including ZH `10^4`/`10^8` `short_tiers`), `ui_windows.settings.locale` has `default == "en"` and no `"options"` key, `gd.registry.files()` contains `0` `l10n/` keys, and `data.bin` byte delta is strictly `0`
  - Edge cases: Attempting to mutate frozen `gd.file("l10n_config").locale_profiles["vi"]` fails (`is_read_only() == true`)

- **AC-2**: `glossary.json` SSOT, `C1–C10` collision linter, and key immutability
  - Given: Clean repo data plus synthetic negative fixtures injecting one violation of each rule `C1–C10` (including `"luyện khí success"`, `"Kim Đan"`, `"Kinh Mạch Đồ"`, `"Khởi Nguyên"` non-exempt, `"secret realm"`, ambiguous `"tầng"`, `"cơ duyên"`/`"kỳ ngộ"` conflation, missing `chan_truyen` context, unaccented `"huyet"`/`"linh luc"`/`"canh gioi"`/`"tho nguyen"`, and `"Fire [Hỏa]"`)
  - When: Running `python -I tools/l10n/lint_glossary.py` on clean repo data and on each negative fixture
  - Then: Clean repo exits `0` with `K_collision == 0` (confirming `"tu vi"`, `"Luyện khí phòng"`, `"Khởi Nguyên"` notable, and `"Sealed Meridian"` pass, all `474` `combat_effects.json` keys and `168` `effect_icons` keys match baseline, and `ui_terms.json` `[[key]]` links resolve); each synthetic fixture fails non-zero reporting its exact rule ID (`C1`..`C10`)
  - Edge cases: Mutating a single key in a temp copy of `combat_effects.json` triggers a hard key-immutability failure

- **AC-3**: `TextNorm.safe_slot_stem()` `W9` CJK short-hash disambiguation and `AC-L10N-04` invariants
  - Given: `TextNorm` invoked with CJK names (`"林风"`, `"张无忌"`, `"劍道第一"`), NFD/NFC pairs (`"L\u0061\u0302m"` vs `"Lâm"`), Windows reserved inputs (`"Còn"`, `"Côn"`, `"CON"`, `"PRN"`, `"AUX"`, `"NUL"`, `"COM1"`, `"LPT9"`, truncated `"con_abc"`), empty/control strings (`""`, `"..."`, `"\u0000\u007F"`), and a 300-char Vietnamese string
  - When: Calling `TextNorm.to_nfc()`, `TextNorm.fold()`, and `TextNorm.safe_slot_stem()`
  - Then: `"林风"` and `"张无忌"` return distinct deterministic `"save_<8hex>"` stems (both `<= 64` bytes, pure `[a-z0-9_]`, `0` `session.rng` draws, identical across repeated calls and NFD/NFC equivalents); `""`/`"..."`/`"\u0000\u007F"` still return `"save"`; `"Còn"`..`"LPT9"` return `"slot_con"`..`"slot_lpt9"`; 300-char input truncates strictly to `<= 64` bytes; `ui_frontend_rule_test.gd` passes with `"WorldDB"` banned
  - Edge cases: Mixed CJK + ASCII input (e.g. `"林风 2"`) keeps ASCII alnum (`"2"`) without colliding with empty-alnum CJK inputs; `max_bytes = 4` clamps `cap = 16` so `"save_<8hex>"` (`13` bytes) always fits

- **AC-4**: `#33` `autoplay.gd` structured `out.chance` and `#36` `TerminalApp._style()` decoupling
  - Given: A seeded `GameSession` executing `breakthrough(true)` and `TerminalApp._style()` formatting breakthrough success, failure, bottleneck, qi-deviation, and rumor lines
  - When: Running `GameSession.breakthrough(true)` and inspecting `autoplay.gd` odds recording and `TerminalApp._style()` styling
  - Then: `breakthrough()` returns numeric `chance` matching the computed breakthrough probability (`0.0 <= chance <= 1.0`), `autoplay.gd` records `st.odds` without regex-scraping `"Roll ... vs ...%."`, `TerminalApp._style()` classifies lines via structured kind/tag metadata rather than Vietnamese/English prose substrings, and `terminal_views.gd` contains zero `"not yet the world you play in"` strings
  - Edge cases: `breakthrough()` failure (insufficient cultivation or cooldown) still returns a clean structured dict without crashing `autoplay.gd` or `TerminalApp._style()`

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/core/text_norm_test.gd`, `tests/unit/l10n/l10n_config_and_data_bin_test.gd`, and `tests/unit/l10n/glossary_lint_test.gd` pass via headless GdUnit4 + `python -I tools/l10n/lint_glossary.py` exits `0`

**Status**: [x] Passing (2026-12-02)
- `python -I tools/l10n/sync_glossary.py --check`: exit `0` (`82` terms across `6` tiers `1a/1b/2/3/4/5`, `ui_terms.json` cross-links verified).
- `python -I tools/l10n/lint_glossary.py`: exit `0` (`K_collision = 0`, `474` `combat_effects.json` keys + `168` `ui_hud.json:fight_screen.effect_icons` keys immutable).
- `python -I tools/run-tests-balanced.py --jobs 4 tests/unit/core/text_norm_test.gd tests/unit/l10n/l10n_config_and_data_bin_test.gd tests/unit/l10n/glossary_lint_test.gd tests/integration/ui/ui_frontend_rule_test.gd tests/unit/session/breakthrough_flow_test.gd`: **PASS — 43 cases across 5 units in 2 buckets, 0 errors, 0 failures, 0 orphans, exit code 0** (`B02`: 4 files / 21 cases in 25.9s; `B01`: `breakthrough_flow_test.gd` 22 cases in 168.1s).
- Adjacent regression suites: `tests/unit/debug_terminal/terminal_hardening_test.gd` (8/8 PASS), `tests/unit/balance/balance_harness_test.gd` (9/9 PASS), `tests/unit/core/game_data_test.gd` (10/10 PASS). *(Note: pre-existing `tests/unit/crafting/refining_data_lint_test.gd:480` checks `str(k).contains("l10n")` instead of `str(k).contains("l10n/")`, which falsely matches top-level `l10n_config.json`; flagged for parent follow-up outside story scope.)*

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/m3-localization/story-002-loc-runtime-locale-format-and-pseudo-loc.md`, `production/epics/m3-localization/story-003-typography-fallbacks-icon-replacement-and-font-check.md`, `production/epics/m3-localization/story-004-tier1-po-migration-live-switch-w8-and-ime-a11y.md`
