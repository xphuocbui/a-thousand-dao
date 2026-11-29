# ADR-0010: String Externalization, Localization, and TextNorm

## Status
Accepted (2026-11-29, user ruling A2; TD-ADR & godot-specialist validated 2026-11-29)

## Date
2026-11-29

## Last Verified
2026-11-29 (Godot 4.7.1 — `4.7.1.stable.official.a13da4feb`; verified empirically via Probes #4 and #5 in `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md`, export probe `production/qa/evidence/tech-setup/export-probe-2026-11-29.md`, live code in `src/ui/settings/player_settings.gd`, `src/ui/theme/rosewood_theme.gd`, `src/gameplay/world/world_db.gd`, `src/ui/hud/hud_readouts.gd`, `src/ui/hud/resource_box.gd`, `src/gameplay/game_data.gd`, `src/core/data/data_registry.gd`, `tests/integration/ui/ui_frontend_rule_test.gd`, `export_presets.cfg`, and `docs/engine-reference/godot/VERSION.md`, `breaking-changes.md`, `deprecated-apis.md`, `modules/ui.md`).

## Decision Makers
The user (2026-11-29 ratifications of `design/gdd/localization.md` **Q1–Q4**, **Author Ruling A4**, and `#3` WorldDB OQ `#6` Option B), with Lead Architect drafting. Fulfills Required ADR #9 ("Game UI framework, localization and accessibility", `docs/architecture/architecture.md:285`, paired with `ADR-0005` and `ADR-0006`).

## Summary
*Ten Thousand Daos* must ship Vietnamese (`vi`) and English (`en`) at launch with zero-refactor Simplified/Traditional Chinese (`zh_CN`/`zh_TW`) readiness, zero tofu on CJK/Vietnamese/UI glyphs, live mid-save locale switching (including frozen quests under `TR-quests-001`), and AccessKit/IME safety — without bloating `data.bin` (`16.55 MB`) or violating `ADR-0006` (`WorldDB.fold()` UI leaks). This ADR establishes a two-tier storage model (raw `.po` / optional `.mo` loaded directly as Godot `Translation` objects in a dedicated `TranslationDomain` with `OptimizedTranslation` **forbidden**, plus lazy per-locale Tier-2 JSON sidecars under `assets/data/l10n/<locale>/` strictly outside `DataRegistry` / `data.bin`), a dependency-injected `RefCounted` `Loc` + `LocaleFormat` service routing 100% of `src/ui/` strings through `Loc.t()`/`Loc.tn()`, a neutral Foundation `src/core/text_norm.gd` (`TextNorm`) pure-GDScript UTF-8 NFC/folding/slot-stem module, `.pck` export filters in `export_presets.cfg`, and empirically verified Godot 4.7.1 AccessKit and Vietnamese IME guards.

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.7 (installed 4.7.1 — `4.7.1.stable.official.a13da4feb`) |
| **Domain** | UI / Core / Input (localization catalogs, typography/fallback fonts, AccessKit announcements, IME suppression, Foundation UTF-8 text normalization) |
| **Layer** | Presentation (`docs/architecture/architecture.md` System Layer Map: `#34 Localization` and `#37 Game UI` sit in `Presentation`; `src/core/text_norm.gd` [`TextNorm`] sits in `Foundation` with zero gameplay or UI dependencies so Foundation, Gameplay, and Presentation can share it without violating `ADR-0006` Decision 4) |
| **Knowledge Risk** | HIGH (Godot 4.5–4.7 postdate the May 2025 LLM cutoff per `VERSION.md`; AccessKit `AccessibilityServer`, `Control.accessibility_live` 4.7 enum move, `OptimizedTranslation.generate()` 4.7 return type and `msgctxt` drop, and runtime `.po`/`.mo` loading without `.import` were directly verified empirically on 4.7.1 in `godot-471-api-probes-2026-11-29.md` Probes #4 & #5) |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`, `docs/engine-reference/godot/breaking-changes.md`, `docs/engine-reference/godot/deprecated-apis.md`, `docs/engine-reference/godot/modules/ui.md`, `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md`, `production/qa/evidence/tech-setup/export-probe-2026-11-29.md` |
| **Post-Cutoff APIs Used** | (1) Godot 4.5+ AccessKit `Control.accessibility_name`, `Control.accessibility_description`, and 4.7-retyped `Control.accessibility_live: AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF = 0`, `LIVE_POLITE = 1`, `LIVE_ASSERTIVE = 2`; moved from `DisplayServer.AccessibilityLiveMode` in 4.7 per `breaking-changes.md:21`, `deprecated-apis.md:39`). (2) Godot 4.5+ `AccessibilityServer` singleton and `DisplayServer.accessibility_*()` tri-state `int` helpers. (3) Godot 4.7 `TranslationDomain` via `TranslationServer.get_or_add_domain()` and direct `ResourceLoader.load()` of `.po`/`.mo` as `Translation` (verified on 4.7.1 in Probe #5). Note: Godot 4.6 CSV plural/context support (`breaking-changes.md:59`) is intentionally **not** used in favor of Gettext `.po`/`.mo`; Godot 4.7 `OptimizedTranslation.generate() -> bool` (`breaking-changes.md:23`) is explicitly **forbidden** because Probe #5 proved it drops all `msgctxt` entries. |
| **Verification Required** | (1) **Phase C / Pre-Production & Release QA Validation Gate (user ruling A2, paired with `ADR-0005`):** Live Windows desktop screen-reader check (NVDA / Narrator) confirming `AccessibilityServer.LIVE_POLITE` announces locale switches and startup quarantine notices. (2) **Phase C / Pre-Production & Release QA Validation Gate (user ruling A2):** Live Windows desktop Telex/VNI/Unikey/EVKey IME check confirming single-letter hotkeys stay suppressed while `LineEdit`/`TextEdit` holds focus or TSF preedit is active and first `Esc` blurs/cancels without closing `GameMenu`. (3) **Phase C / Pre-Production & Release QA Validation Gate (user ruling A2):** Exported release `.pck` smoke boot confirming `assets/l10n/ui/*.po` (or `.mo`), `assets/data/l10n/<locale>/*.json`, and bundled CJK/symbol subset fonts load with `0` errors and `0` tofu (`G_tofu == 0`) inside `TenThousandDaos.pck` (once Phase L1 assets land). (4) Automated CI verification that `RatingWorkerPool._prepare()` `data.bin` has `0`-byte delta with populated `assets/data/l10n/` overlays. |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | **ADR-0002** (Random Streams, Accepted — zero `session.rng` draws on localization/dialogue lookup; UTF-8 NFC normalized keys for `RngUtils.stable_hash()`); **ADR-0012** (`docs/architecture/adr-0012-data-driven-config-and-registry.md`, Data-Driven Config & Registry, Accepted — `DataRegistry.load_dir()` flat-directory scan guaranteeing `0`-byte `assets/data/l10n/` exclusion from `_files` and `data.bin`, `schema_version: 1` envelope on `l10n_config.json` / `glossary.json` / `ui_terms.json` / `combat_effects.json`, and relocation of `GameData`'s `5` display helpers). |
| **Enables** | **ADR-0005** (`docs/architecture/adr-0005-tooltip-layer.md`, Tooltip Layer, Accepted — `TooltipLayer` live re-rendering of locked tooltips on `Loc.locale_changed`, `[[key\|shown]]` / `[[key]]` syntax preserved by `en_PSEUDO`, AccessKit tooltip coordination); **ADR-0006** (`docs/architecture/adr-0006-game-session-facade.md`, GameSession Facade & Frontend Rule, Accepted — Decision 4 `"WorldDB"` ban in `src/ui/` via `TextNorm.fold()` and `ui_frontend_rule_test.gd`, Decision 6 `BackgroundCall` busy guard blocking mid-job locale switches); **ADR-0011** (`docs/architecture/adr-0011-save-format-and-worlddb-persistence.md`, Save Format & WorldDB Persistence, Accepted — consumes Foundation `TextNorm.safe_slot_stem()` for `AC-SL-03b` / `AC-SL-22` and persists frozen multi-stage quest `(template_id, offer_variant_idx, stages[i].text_variant_idx, bound_params)` + chronicle `(text_key, text_params)` / `event.data.id`); `#34` Localization Phases L1–L4 (`AC-L10N-01..20`); `#35` Guidance Layer semantic key resolution (`alert.*`, `hint.*`, `delta.*`, `odds.*`); zero-refactor post-launch `zh_CN` and `zh_TW` enablement. |
| **Blocks** | `#34` Localization Phase L1–L4 implementation stories; `ADR-0011` `SaveStore` / `GameMenu` slot-stem normalization (`AC-SL-03b`, `AC-SL-22`); adding `"WorldDB"` to `ui_frontend_rule_test.gd` `BANNED_NAMES` (`#3` OQ `#6`); `/architecture-review` PASS gate for `TR-ui-001` and `TR-quests-001`. |
| **Ordering Note** | Accepted in the Phase C Milestone 0 ADR batch alongside `ADR-0005`, `ADR-0006`, `ADR-0011`, and `ADR-0012`. In implementation, Phase L1 (`src/core/text_norm.gd`, `l10n_config.json`, `Loc`/`LocaleFormat` skeleton, `RosewoodTheme` fallback fonts, tracking the updated `export_presets.cfg` `exclude_filter`) lands first so `ADR-0011` (`TextNorm.safe_slot_stem()`) and `ADR-0006` (`"WorldDB"` UI ban) can close immediately before Phase L2 migrates the `1,754+` `src/ui/` string sites. |

## Context

### Problem Statement
*Ten Thousand Daos* serves both Vietnamese/Sinosphere *tu tiên* players expecting idiomatic Hán-Việt prose and classical honorifics and English-speaking strategy/roguelite players needing crisp, scannable mechanics (`design/gdd/game-concept.md:438, 447`, `TR-ui-001`). Auditing the live repository at baseline commit `83a50f64` alongside empirical Godot 4.7.1 probes (`godot-471-api-probes-2026-11-29.md`, `export-probe-2026-11-29.md`) exposed six concrete architectural problems that require a binding ADR before Phase L1 implementation starts:

1. **No catalog runtime architecture and a silent Godot 4.7.1 `OptimizedTranslation` data-loss trap:** `src/ui/` contains `1,754` bare `tr()` calls around raw English prose with zero `.po`/`.mo` catalogs installed. Godot's older documentation commonly recommends `OptimizedTranslation.generate()`, yet Probe #5 empirically proved on Godot 4.7.1 that `OptimizedTranslation.generate(tr)` returns `true` while **silently dropping every `msgctxt` contextualized entry** (`WARNING: OptimizedTranslation does not support context, ignoring message ...`). Dropping `msgctxt` breaks mandatory disambiguation pairs (`"realm_layer"` vs `"tech_layer"`, `"sect_rank"` vs `"item_provenance"`, `"tight_hud"` vs `"rich_header"`, `"season_summer"` vs `"grade_lower"`).
2. **`12.36 MiB` bulk data corpus vs. `16.55 MB` `data.bin` rating-worker budget:** `assets/data/` holds `67` top-level JSON files (`12.36 MiB` / `12.97 MB`). Inlining translated strings for `vi`, `en`, `zh_CN`, and `zh_TW` directly into base JSONs would multiply `DataRegistry._files` and Power Rankings (`#44`) `data.bin` (`16.55 MB`) by `2–4×`, slowing headless rating workers (`ADR-0003` D13) and `#33` balance runs for zero simulation benefit.
3. **Fragmented formatters, hardcoded 2-branch switches, and global `TranslationServer` coupling:** `HudReadouts.separators()` (`src/ui/hud/hud_readouts.gd:39`) branches on `TranslationServer.get_locale().begins_with("vi")`; `HudReadouts.years_left_text()` hardcodes `"%d y"`; `GameData` owns `5` player-facing display helpers (`src/gameplay/game_data.gd:138-224`, emitting `"%s years %s"` and `"[Hỏa]"` square brackets); `MapScreen` and `GameWindow` call private `Breakdown._fmt`; `PlayerSettings` (`src/ui/settings/player_settings.gd`) has no `"locale"` key and validates options statically; and bare `tr()` calls rely on global `TranslationServer` state, preventing uniform `"[MISSING:<key>]"` sentinels, BBCode-safe `en_PSEUDO`, and isolated GdUnit4 unit tests (`AGENTS.md`).
4. **Foundation layering violation (`ADR-0006` D4) and cross-platform normalization gaps:** `8` UI scripts call `WorldDB.fold()` across `19` lines (`20` expressions), blocking `"WorldDB"` from `ui_frontend_rule_test.gd`'s `BANNED_NAMES` (`world-database.md` OQ `#6`). Meanwhile, `WorldDB.fold()` (`src/gameplay/world/world_db.gd:476-484`) assumes precomposed NFC input (breaking macOS/IME NFD hashing in `RngUtils.stable_hash()`), and `SaveStore` / `GameMenu.slot_name()` lack folded Windows reserved DOS device-name (`CON`/`NUL`/`AUX`/`PRN`/`COM1–9`/`LPT1–9`) protection (`save-load.md` `AC-SL-03b`/`AC-SL-22`).
5. **Typography tofu, missing italic wiring, and `.pck` export hygiene:** `RosewoodTheme` (`src/ui/theme/rosewood_theme.gd:60-95`) ships zero CJK or geometric symbol fallback fonts (causing tofu on live `宗`, `金 木 水 火 土`, `5,785` `name_han` entries, `10` `tie_kinds` placeholders, and `24` `src/ui/` symbols), leaves bundled `literata_italic_vf.ttf` unwired on `RichTextLabel`, and leaves Cormorant Garamond headings (`1.211×` native `hhea`) unpadded for stacked Vietnamese uppercase double-diacritics. In `export_presets.cfg`, `[preset.1]` `"Windows Desktop"` already includes `*.po, *.mo, *.json, *.otf, *.ttf` and now excludes `reports/*, docs/*, addons/gdUnit4/*` locally (`210.37 MB` saved, `export-probe-2026-11-29.md` §4 addendum; preset must be preserved when tracked in git).
6. **Godot 4.7.1 AccessKit & IME API gotchas:** Probe #4 empirically proved on Godot 4.7.1 that (a) `Control.accessibility_live` uses `AccessibilityServer.AccessibilityLiveMode` (not `DisplayServer.AccessibilityLiveMode`), (b) `DisplayServer.accessibility_should_*()` / `accessibility_screen_reader_active()` return **tri-state `int`** (`-1`/`0`/`1`, where `-1` is truthy in GDScript!), and (c) unguarded `DisplayServer.ime_get_text()` logs an engine `ERROR` in headless CI when `DisplayServer.FEATURE_IME` is unsupported.

### Constraints
- **Engine & Language:** Godot 4.7.1, pure GDScript (`RefCounted` services, zero custom C++/GDExtension required for text normalization or catalog loading).
- **No Global Autoload Singletons (`AGENTS.md`):** Localization and formatting services must be dependency-injectable and unit-testable in GdUnit4 without mutating global `TranslationServer` state across tests.
- **Zero Simulation / RNG / Snapshot Impact (`ADR-0002`, `ADR-0006`, `ADR-0012`):** Reading or switching locales must execute `0` `WorldDB` writes, `0` `session.rng` draws, and add `0` bytes to `DataRegistry._files` and `data.bin` (`<= 16.55 MB`).
- **Strict Key Immutability:** `assets/data/combat_effects.json` (`474` keys) and `assets/data/ui_hud.json:fight_screen.effect_icons` (`168` keys) must never be renamed or translated as keys.
- **Dev-Only Exemptions:** `#36` Debug Terminal (`src/debug_terminal/`) and `#33` Balance Harness (`tools/balance/`) remain unlocalized.
- **Release Packaging Budget:** Bundled Launch OFL CJK serif subset font `<= 4.0 MB`; optional OFL geometric symbol subset `< 50 KB`; all localization assets reachable via `res://` inside `TenThousandDaos.pck`.

### Requirements
- Satisfy `TR-ui-001` ("2D ink-wash UI in Vietnamese, Chinese and English, with accessibility") and `TR-quests-001` ("once made, its brief is stored in the save and not regenerated" — extended cleanly to re-render frozen multi-stage briefs across mid-save locale switches without altering bound parameters, stages, or rewards).
- Satisfy all architectural handoff items in `design/gdd/localization.md:568-575` (`Required Architecture Handoff — ADR-0010`) and support all acceptance criteria `AC-L10N-01` through `AC-L10N-20`.
- Support live instant locale switching (`< 50 ms` overlay swap) with zero restart, zero modal/locked-tooltip dismissal, and zero `BackgroundCall` races.
- Support zero-refactor post-launch enablement of `zh_CN` and `zh_TW` purely via data (`assets/data/l10n_config.json`, `.po` catalogs, `assets/data/l10n/<locale>/` sidecars).

## Decision

### 1. Two-Tier String Externalization & Runtime Loading (Probe #5)

1. **Tier-1 UI & `#35` Guidance Catalogs — Gettext `.po` (Dev/CI) / Optional `.mo` (Release) Loaded Directly as `Translation`:**
   - All player-facing UI chrome, menus, tooltips, HUD readouts, refusal errors, AccessKit strings, and `#35` Guidance records (`ui.*`, `alert.*`, `hint.*`, `delta.*`, `odds.*`, `stat.*`, `cal.*`, `fmt.*`, `err.*`, `a11y.*`) live as semantic dot-keys in **`assets/l10n/ui/<locale>.po`** (`vi.po`, `en.po`; post-launch `zh_CN.po`, `zh_TW.po`).
   - At runtime, `Loc` loads the catalog via **`ResourceLoader.load(path) as Translation`** — empirically verified on Godot 4.7.1 (Probe #5) to work directly for both raw `.po` and compiled GNU gettext `.mo` files (from both `res://` inside `.pck` and OS paths) with **zero editor `.import` files required**, preserving UTF-8 Vietnamese diacritics, `msgctxt`, `msgid_plural`, and `Plural-Forms` headers (`nplurals=1; plural=0;` for `vi`/`zh_CN`/`zh_TW`; `nplurals=2; plural=(n != 1);` for `en`).
   - Note that **`TranslationPO` does not exist in Godot 4.7.1** (`ClassDB` verified in Probe #5); all catalog references are typed as `Translation`.
   - **`OptimizedTranslation` is strictly FORBIDDEN:** Although `OptimizedTranslation.generate(from: Translation) -> bool` returns `true` in Godot 4.7.1 (`breaking-changes.md:23`), Probe #5 proved it **drops every `msgctxt` contextual entry and contextualized plural** (`WARNING: OptimizedTranslation does not support context, ignoring message ...`). Catalogs must remain uncompressed `Translation` objects loaded directly from `.po` (default in dev/CI and acceptable at release for ~2,000 UI keys) or build-time compiled `.mo` if release load profiling later favors binary gettext — both produce identical `Translation` objects with full `msgctxt` fidelity.
   - **Why Gettext `.po` over Godot 4.6 CSV:** Although Godot 4.6 added CSV plural and context columns (`breaking-changes.md:59`), `.po` is selected for mature translator tooling (Poedit, Weblate, Crowdin), clean multiline prose git diffs, translator comment annotations (`#.` / `#:`), and explicit `Plural-Forms` header validation in CI.
   - **Dedicated `TranslationDomain` isolation:** Runtime UI loads catalogs into a dedicated domain (`TranslationServer.get_or_add_domain(&"game_ui")`), keeping main-domain engine translations separate. Unit tests instantiate an isolated `TranslationDomain.new()` (or inject an in-memory `Translation` / `Dictionary` test double) directly into `Loc.new(...)`, achieving zero global `TranslationServer` pollution across parallel GdUnit4 suites.

2. **Tier-2 Bulk Domain Prose Overlays — Lazy Per-Locale JSON Sidecars Excluded from `DataRegistry` & `data.bin`:**
   - The `67` top-level files in `assets/data/*.json` (`12.36 MiB`) remain single-language simulation/structural SSOTs. Translated display fields live in per-locale sidecar overlays at **`assets/data/l10n/<locale>/<domain>.json`** (`"schema_version": 1`):
     ```json
     {
       "schema_version": 1,
       "locale": "en",
       "domain": "traits",
       "records": {
         "sword_heart": { "name": "Sword Heart", "summary": "..." }
       }
     }
     ```
   - `Loc` reads sidecars directly via a dedicated lazy domain cache (`_overlays[locale][domain]`), cleared and rebound on `set_locale()` (`< 50 ms`) and never loaded during headless simulation, rating workers, or `#33` balance runs.
   - **Zero-byte `data.bin` guarantee (`ADR-0012` coordination):** Because `DataRegistry.load_dir("res://assets/data")` (`src/core/data/data_registry.gd:25`) enumerates top-level files only via `DirAccess.get_files_at()` and never traverses subdirectories, `assets/data/l10n/<locale>/*.json` is structurally excluded from `DataRegistry._files` and `RatingWorkerPool._prepare()`'s `data.bin` (`0` bytes added to the `16.55 MB` snapshot budget, `0 ms` rating-worker overhead).
   - **Strict key immutability:** `assets/data/combat_effects.json` (`474` keys) and `assets/data/ui_hud.json:fight_screen.effect_icons` (`168` mappings) keys are **never** translated or renamed; localized display labels/descriptions live solely in `assets/data/l10n/<locale>/combat_effects.json` keyed by the immutable canonical English key.
   - **Frozen Save Re-Rendering (`TR-quests-001` & Chronicle Logs):**
     - Newly generated frozen quest records (`quest_generator.gd`) persist `template_id`, `offer_variant_idx: int`, per-stage `stages[i].text_variant_idx: int`, immutable bound parameters (`slots`, `params`, `offerer_id`, `place_id`, `adversary_id`, `source_fact_id`, `source_fact`), **and** retained pre-rendered fallback strings (`name`, `stake_text`, `offer_text`, `stages[i].title`, `stages[i].text`). At display time, `Loc.render_quest(quest_rec, query_ctx)` resolves the template + variant indices in the active locale and interpolates localized entity/slot labels, falling back to the retained strings if `template_id` is absent or retired.
     - Authored chronicle events from `world_history.json` resolve by `event.data.id` (`world_builder.gd:275`, reading `text_vi`/`text_en` or `assets/data/l10n/<locale>/world_history.json`), while newly logged `WorldDB` chronicle events and epitaphs accept optional `(text_key, text_params)` alongside retained `text`. Pre-`#34` saves lacking these fields render their stored strings verbatim.

### 2. `.pck` Export Packaging & `RosewoodTheme` Typography (`export_presets.cfg`)

1. **`[preset.1]` `"Windows Desktop"` Export Filters (`export_presets.cfg`):**
   - Retain `export_filter="all_resources"` and `include_filter="*.json, *.bin, *.po, *.mo, *.otf, *.ttf, *.webp, *.png"`, empirically proven in `export-probe-2026-11-29.md` (§3c) to match extensions at arbitrary subdirectory depth inside `TenThousandDaos.pck`. This guarantees packaging of:
     - `assets/l10n/ui/*.po` (and optional `*.mo`);
     - `assets/data/l10n/<locale>/*.json` plus `assets/data/l10n_config.json` and `assets/data/glossary.json`;
     - Bundled OFL CJK serif subset fallback (`<= 4.0 MB`, `assets/fonts/cjk/noto_serif_cjk_subset.otf` or `.ttf`) and optional OFL geometric symbol fallback (`< 50 KB`, `assets/fonts/symbols/noto_symbols2_subset.ttf`).
   - `[preset.1]` `exclude_filter` now includes **`reports/*, docs/*, addons/gdUnit4/*`** locally alongside `prototypes/*, design/*, production/*, tools/*, studio-tests/*, tests/*` (preserve when tracking `export_presets.cfg` in git):
     ```ini
     exclude_filter="prototypes/*, design/*, production/*, tools/*, studio-tests/*, tests/*, reports/*, docs/*, addons/gdUnit4/*"
     ```
     This saved `210.37 MB` (`220,589,440` bytes; `TenThousandDaos.pck` dropped from `2.27 GB` to `2.06 GB`, `export-probe-2026-11-29.md` §4 addendum) without affecting any runtime asset.
2. **`RosewoodTheme` Font Stack & Two-Sided Diacritic Line-Height Invariant (`src/ui/theme/rosewood_theme.gd`):**
   - `RosewoodTheme.build()` loads `theme.fonts.body_italic` (`literata_italic_vf.ttf`), `theme.fonts.cjk_fallback` (`<= 4.0 MB` OFL serif CJK subset), and optional `theme.fonts.symbol_fallback` (`< 50 KB` OFL geometric symbol subset), appending `[cjk_fallback, symbol_fallback]` to `FontVariation.fallbacks` on `body`, `strong`, `italics`, `bold_italics`, and `heading`.
   - Wire `italics_font` (weight `400`, `tnum`) and `bold_italics_font` (weight `600`, `tnum`) onto `RichTextLabel`.
   - Apply an explicit `line_spacing` override on Cormorant Garamond heading variations (`HeadingLabel`, `TitleLabel`, `WoodHeading`) so all faces satisfy the two-sided double-diacritic uppercase invariant (`1.35 <= effective_line_height / px <= 1.55` and `rendered_glyph_bbox_h <= effective_line_height`, respecting Literata's native `1.485×` `hhea` while lifting Cormorant's native `1.211×` `hhea` above its `1.380×` `winAsc+winDesc`), verified headlessly by extended `tools/asset-pipeline/ui/font_check.gd`.

### 3. Dependency-Injected `Loc` & `LocaleFormat` Service Topology (Author Ruling A4)

1. **No Global Autoload — Root-Constructed, Dependency-Injected `RefCounted` Services:**
   - `Loc` (`src/ui/l10n/loc.gd`, `class_name Loc extends RefCounted`) owns the active locale code, `l10n_config.json` profiles (`schema_version: 1`), dedicated `TranslationDomain` (or test double), lazy Tier-2 sidecar overlay cache, `en_PSEUDO` transformer, and `locale_changed(new_locale: String)` signal.
   - `LocaleFormat` (`src/ui/l10n/locale_format.gd`, `class_name LocaleFormat extends RefCounted`) is a pure stateless/profile-driven formatter held by `Loc` (exposed as `loc.fmt`) that unifies:
     - Locale separators and data-driven `short_tiers` (`en`: `k`/`M`, `vi`: `N`/`Tr`, `zh`: `万`/`亿` at `div = 10_000` / `100_000_000`, consistent truncation toward zero);
     - Market `#20` F5 `decompose_lt()` (Plain, Full Graded, Z1 Compact Graded with exact integer tenths `<= 42 px` VI / `<= 36 px` EN inside the synced `112 px` compact `ResourceBox` `52 px` text budget);
     - Ordinals (`n <= 0 -> "—"`, `"1,240th"` / `"Hạng 1.240"` / `"第1,240名"`), `Thiên Nguyên lịch` seasons & dates, `years_left_text()`, and `lifespan_text()`;
     - Relocated `GameData` display helpers (`stat_name`, `format_mod`, `grade_name`, `element_name`, and `element_label` → `element_display(id, context)`, matching all `5` relocated helpers in `ADR-0012:74` and retiring `"%s years %s"` and `"[Hỏa]"` square brackets — closing `#1` OQ `#4`) and UI `Breakdown._fmt` replacements (`map_screen.gd:3535`, `game_window.gd:401` — closing `#2` OQ-2). Thin deprecated wrappers remain on `GameData` during rollout for `#36` Debug Terminal and legacy unit tests.
   - `MapScreen` constructs one `Loc` instance at startup and injects it into `WindowHost`, `FullScreenHost`, HUD widgets (including `ResourceBox.set_resource_name()`), `TooltipLayer`, `WikiData`, `DialogueVoice`, and dormant `LlmService`.
2. **Mandatory `100% Loc.t()` / `Loc.tn()` Routing in `src/ui/` (Author Ruling A4 Option A):**
   - **100% of string lookups in `src/ui/` must call `loc.t(key, params, ctx)` or `loc.tn(key, plural_key, n, params, ctx)`**. Bare `tr()`, `tr_n()`, and `TranslationServer.translate()` in `src/ui/` are **banned** (enforced by `tools/l10n/lint_strings.py` in Phase L2).
   - **Uniform lookup pipeline (Formula F1 of `localization.md`):**
     - **Float-safe plural index:** For `nplurals = 2` locales (`en`, `en_PSEUDO`), pass `1` to `TranslationDomain.translate_plural()` only when `is_equal_approx(absf(float(n)), 1.0)`, else `2` (so `1.4` renders `"1.4 seasons away"`, never `"1.4 season away"`); for `nplurals = 1` locales (`vi`, `zh_CN`, `zh_TW`), always pass `1`.
     - **Single-pass non-recursive `{token}` substitution:** Parameters are substituted in one regex/token scan over the resolved template so user/NPC strings containing `"{evil}"` are never re-expanded.
     - **Deterministic dev sentinels:** Unresolved Tier-1 keys return `"[MISSING:<key>]"` (or `"[MISSING:<ctx>|<key>]"`), and unresolved Tier-2 fields return `"[MISSING:<domain>.<id>.<field>]"` when `strict_missing_markers == true` (dev/CI), degrading gracefully to base text only when `strict_missing_markers == false` (release).
     - **BBCode-safe `««...»»` `en_PSEUDO` mode:** When `active_locale == "en_PSEUDO"`, `Loc` resolves the `"en"` template and transforms mutable spans **before** `{token}` substitution (preserving `{token}`, `[bbcode]`, `[[key|shown]]`, and bare `[[key]]` verbatim), expanding by `+40%` with accented stress glyphs (`a->ậ`, `e->ệ`, `o->ộ`, `u->ự`, `d->đ`) framed in `««...»»` (`U+00AB`/`U+00BB`, `0` tofu, zero BBCode bracket collision).
   - **Zero 2-branch locale switches:** Every locale-varying rule (`sep_thou`, `sep_dec`, `short_tiers`, `lt_units_full`, `lt_units_z1`, `ordinal_mode`, `seasons`, `address_mode`, `nplurals`, `has_parenthetical_gloss`) is read from `assets/data/l10n_config.json:locale_profiles[locale]`. Hardcoded `if locale.begins_with("vi")` / `if locale == "vi"` checks are forbidden in `src/`.
3. **Single `enabled_locales` SSOT, Boot Detection, & Live Switch Pipeline:**
   - `assets/data/l10n_config.json:enabled_locales` is the sole SSOT for valid locale codes. `assets/data/ui_windows.json:settings.locale` stores only `{"default": "en"}`.
   - At boot, `MapScreen` injects `l10n_config.enabled_locales` (plus `"en_PSEUDO"` when `--dev-locales` or `--locale=en_PSEUDO` is passed) into `PlayerSettings`'s `"locale"` options **before** `PlayerSettings.value("locale")` clamps it. When `not settings.is_stored("locale")` (first launch), `OS.get_locale_language()` selects `"vi"` for Vietnamese or `"zh_TW"`/`"zh_CN"` once enabled, else `"en"`.
   - On `PlayerSettings.set_value("locale", new_locale)`:
     1. Reject with `loc.t("err.busy.season_resolving")` if `BackgroundCall` turn/save/load job is active (`ADR-0006` D6).
     2. Swap `TranslationDomain` locale override (`"en"` when `en_PSEUDO`), clear/rebind the Tier-2 overlay cache (`< 50 ms`), and emit `loc.locale_changed(new_locale)`.
     3. Refresh mounted HUD (`MapScreen`, `ResourceBox.set_resource_name()`), open windows, queued toasts (`(key, params)`), `WikiData` cache, `DialogueVoice`, dormant `LlmService.language`, and `TooltipLayer` (close transient hover tips; re-render locked tooltips and open blocking Event Cards in place without dismissal or choice reset).
     4. Execute `0` `WorldDB` writes and `0` `session.rng` draws (`ADR-0002`).

### 4. Pure-GDScript UTF-8 NFC, Folding, & Slot-Stem Module (`src/core/text_norm.gd`)

1. **Neutral Foundation Placement (`class_name TextNorm extends RefCounted`):**
   - Placed at **`src/core/text_norm.gd`** in the Foundation layer with zero domain, `WorldDB`, `GameData`, or UI imports.
   - `WorldDB.fold(text)` (`src/gameplay/world/world_db.gd:476-484`) becomes a 1-line delegating wrapper to `TextNorm.fold(text)`.
   - All `19` UI lines (`20` call expressions) across `8` UI scripts (`dao_do_screen.gd`, `codex_window.gd`, `inventory_window.gd`, `news_window.gd`, `places_panel.gd:975`, `rankings_window.gd`, `relationships_window.gd`, `wiki_window.gd`) migrate to `TextNorm.fold()`, closing `design/gdd/world-database.md` OQ `#6` (Option B), and `"WorldDB"` is added to `BANNED_NAMES` in `tests/integration/ui/ui_frontend_rule_test.gd` (`ADR-0006` D4).
2. **Pure-GDScript Canonical UTF-8 NFC Composition (`TextNorm.to_nfc(text: String) -> String`):**
   - Godot 4.7.1 exposes no cross-platform GDScript `String.normalize_nfc()` helper; pulling in ICU via GDExtension solely for Vietnamese/Latin NFC would add native build/packaging complexity across OSes.
   - `TextNorm.to_nfc()` implements an exact, deterministic, ASCII-fast-path pure-GDScript canonical composition table covering all **`132` precomposed accented Vietnamese vowels** (`66` lowercase + `66` uppercase across `U+00C0..U+1EF9`, handling single-mark and two-mark combinations of circumflex `U+0302`, breve `U+0306`, horn `U+031B` with tone marks `U+0300`, `U+0301`, `U+0303`, `U+0309`, `U+0323` in either canonical or reversed combining order; alongside `đ`/`Đ` and 12 ASCII vowels, covering all `146` Vietnamese letters) plus common Latin combining marks.
   - Guarantees byte-identical `RngUtils.stable_hash()` inputs across Windows/macOS/Linux filesystems and IMEs (`deterministic-sim-core.md` Rule 2).
3. **Diacritic Folding & Safe Cross-Platform Save Slot Stem (`TextNorm.fold()`, `TextNorm.safe_slot_stem()`):**
   - `TextNorm.fold(text)`: ASCII fast-path (`text.to_lower()` when all codepoints `< 128`), else `to_nfc(text).to_lower()` mapped via a `67`-entry O(1) dictionary (`66` lowercase accented Vietnamese vowels + `đ` → `a..d`).
   - `TextNorm.safe_slot_stem(text: String, max_bytes: int = 64) -> String` (shared by `SaveStore` and `GameMenu.slot_name()` per `ADR-0011`, closing `save-load.md` `AC-SL-03b` & `AC-SL-22`):
     1. Clamp `cap = maxi(16, max_bytes)`.
     2. Fold via `fold(text)`, strip ASCII control chars (`0x00–0x1F`, `0x7F`), collapse non-`[a-z0-9]` runs to single `_`, trim leading/trailing `_`, and replace `""`/`"."`/`".."` with `"save"`.
     3. Truncate to `<= cap` bytes, re-trim trailing `_`, and fallback empty to `"save"` **before** the Windows reserved-name check (so truncation can never expose a bare device name like `"con_abc"` → `"con"`).
     4. Prefix `"slot_"` if the stem matches any of the 22 Windows reserved DOS device names (`con`, `prn`, `aux`, `nul`, `com1`–`com9`, `lpt1`–`lpt9`), catching folded Vietnamese `"Còn"`/`"Côn"` → `"slot_con"`.

### 5. AccessKit Live-Region Announcements & Vietnamese IME Guard (Probe #4)

1. **AccessKit Live-Region Status Node (`AccessibilityServer.AccessibilityLiveMode`):**
   - `MapScreen` mounts a dedicated, visually hidden (off-screen or `1×1` transparent, `mouse_filter = MOUSE_FILTER_IGNORE`, `focus_mode = FOCUS_NONE`) live-region `Label` configured with:
     ```gdscript
     _a11y_live_region.accessibility_live = AccessibilityServer.LIVE_POLITE
     ```
     *(Godot 4.7 moved `Control.accessibility_live`'s enum from `DisplayServer.AccessibilityLiveMode` to `AccessibilityServer.AccessibilityLiveMode`: `LIVE_OFF = 0`, `LIVE_POLITE = 1`, `LIVE_ASSERTIVE = 2`; verified on 4.7.1 in Probe #4, `breaking-changes.md:21`, `deprecated-apis.md:39`.)*
   - On `loc.locale_changed(new_locale)`, after refreshing mounted controls and `ResourceBox` accessible names, `MapScreen` sets `_a11y_live_region.text` (clearing and re-setting on the next frame if identical) to `loc.t("a11y.locale_switched", {"locale_name": native_name})` so NVDA/Narrator politely announces the language change without interrupting focus. The same polite live region announces non-auto-dismissing startup profile quarantine notices from `CodexStore.take_notice()` / `AchievementStore.take_notice()` (`ADR-0011`).
2. **Mandatory Tri-State `int` Accessibility Query Rule (Godot 4.7.1 Gotcha, Probe #4):**
   - `DisplayServer.accessibility_should_increase_contrast()`, `accessibility_should_reduce_animation()`, `accessibility_should_reduce_transparency()`, and `accessibility_screen_reader_active()` return **tri-state `int`**: `1` (enabled), `0` (disabled), **`-1` (unknown / unsupported / headless)**.
   - Because `-1` is **truthy** in GDScript, callers **must never** write `if DisplayServer.accessibility_should_increase_contrast():` — they **must always** test `== 1` (e.g., `DisplayServer.accessibility_screen_reader_active() == 1`).
3. **Vietnamese IME (Telex / VNI / Unikey / EVKey) & `Esc` Focus Guard (Probe #4):**
   - A single helper `InputGuards.is_text_input_active(viewport: Viewport) -> bool` (in `src/ui/input/input_guards.gd`) suppresses all single-letter window hotkeys (`Q, V, C, I, M, S, J, R, W, B, P, D`) whenever **either**:
     1. **Focus guard (authoritative on Windows for Unikey / EVKey, which bypass TSF preedit and inject synthetic `Backspace` + `WM_CHAR`):** `var fo := viewport.gui_get_focus_owner(); fo is LineEdit or fo is TextEdit`; **or**
     2. **OS/TSF IME preedit guard (strictly feature-gated for Godot 4.7.1):**
        ```gdscript
        if DisplayServer.has_feature(DisplayServer.FEATURE_IME):
            if not DisplayServer.ime_get_text().is_empty() or DisplayServer.ime_get_selection().y > 0:
                return true
        ```
        *(Probe #4 proved calling `DisplayServer.ime_get_text()` without `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` logs an engine `ERROR` in headless CI and unsupported display servers.)*
   - In `map_screen.gd:3396-3400` and `game_menu.gd:895`, `KEY_ESCAPE` checks `InputGuards.is_text_input_active()` first: if a `LineEdit`/`TextEdit` holds focus (or IME composition is active), the first `Esc` cancels composition / releases focus (`release_focus()`) instead of closing `GameMenu` or the active window.

### Architecture Diagram
```text
assets/l10n/ui/<locale>.po (.mo)      assets/data/l10n/<locale>/<domain>.json      assets/data/l10n_config.json
       │ ResourceLoader.load()                │ lazy JSON load (OUTSIDE                     │ via GameData
       │ as Translation (NO                   │ DataRegistry._files & data.bin!)             │ (schema_version: 1)
       │ OptimizedTranslation!)               ▼                                             ▼
       ▼                            ┌─────────────────────────────────────────────────────────────────┐
TranslationDomain (&"game_ui") ────►│  Loc (RefCounted, DI at MapScreen) ──► LocaleFormat (loc.fmt)   │
  (or isolated domain in tests)     │  · t(key, params, ctx) / tn(...)       · format_int / decimal   │
                                    │  · resolve_data(domain, id, field)     · short_number (tiers)   │
PlayerSettings ("locale") ─────────►│  · render_quest(rec, ctx)              · decompose_lt (#20 F5)  │
  (options injected from            │  · en_PSEUDO (««...»», pre-subst)      · ordinal / calendar     │
   l10n_config.enabled_locales)     │  · signal locale_changed(locale)       · stat/mod/element/grade │
                                    └──────┬──────────────────────────┬───────────────────────────────┘
                                           │ injected                 │ live refresh (blocked if busy)
                 ┌─────────────────────────┼──────────────────────────┼──────────────────────┐
                 ▼                         ▼                          ▼                      ▼
       MapScreen / HUD             WindowHost / TooltipLayer     DialogueVoice         AccessKit Live Region
     (ResourceBox, Z1..Z5)        (WikiData, locked tips,       (12-row address,      (AccessibilityServer
       + RosewoodTheme             Event Cards, Quests)          NFC stable_hash)       .LIVE_POLITE)
     (CJK + symbol fallbacks)                                           │
                                                                        ▼
Foundation (src/core/text_norm.gd):  TextNorm.to_nfc() · TextNorm.fold() · TextNorm.safe_slot_stem()
  ▲ shared with zero UI/WorldDB coupling by: UI search (8 scripts), WorldDB.fold(), RngUtils, SaveStore (ADR-0011)
```

### Key Interfaces
```gdscript
# Foundation: src/core/text_norm.gd (pure stateless RefCounted; zero gameplay/UI/WorldDB imports)
class_name TextNorm extends RefCounted
static func to_nfc(text: String) -> String
static func fold(text: String) -> String
static func safe_slot_stem(text: String, max_bytes: int = 64) -> String

# Presentation: src/ui/l10n/loc.gd (dependency-injected RefCounted; NO Autoload)
class_name Loc extends RefCounted
signal locale_changed(new_locale: String)
var fmt: LocaleFormat

func _init(l10n_cfg: Dictionary, domain: TranslationDomain = null, catalog_dir: String = "res://assets/l10n/ui", overlay_root: String = "res://assets/data/l10n") -> void
func active_locale() -> String
func enabled_locales(include_dev: bool = false) -> PackedStringArray
func set_locale(locale: String) -> String                              # clamps via enabled_locales; swaps domain & overlays (< 50 ms); emits locale_changed
func t(key: String, params: Dictionary = {}, ctx: String = "") -> String
func tn(key: String, plural_key: String, n: Variant, params: Dictionary = {}, ctx: String = "") -> String
func resolve_data(domain: String, record_id: String, field: String, base_rec: Dictionary = {}, base_locale: String = "vi") -> String
func render_quest(quest_rec: Dictionary, resolver: Callable) -> Dictionary   # TR-quests-001 frozen brief re-render + fallback
func render_chronicle(event_rec: Dictionary, resolver: Callable) -> String   # event.data.id / (text_key, text_params) / event.text

# Presentation: src/ui/l10n/locale_format.gd (pure profile-driven formatter owned by Loc)
class_name LocaleFormat extends RefCounted
func format_int(n: int) -> String
func format_decimal(x: float, decimals: int = 1) -> String
func format_pct(x: float, decimals: int = 0, signed: bool = false) -> String
func format_short_number(x: float) -> String                           # data-driven short_tiers (k/M, N/Tr, 万/亿)
func decompose_lt(val: float, mode: String, is_delta: bool = false) -> String  # Market #20 F5 ("plain"|"plain_z1"|"graded"|"graded_z1")
func format_ordinal(n: int) -> String                                  # n <= 0 -> "—"
func season_name(season_idx: int) -> String                            # posmod(season_idx, 4)
func format_date(year: int, season_idx: int, compact: bool = false) -> String
func years_left_text(age: float, lifespan: float) -> String
func element_display(element_id: String, context: String = "tight_hud") -> String
func format_mod(stat_id: String, value: float) -> String
func grade_name(value: float) -> String

# Presentation: src/ui/input/input_guards.gd (Vietnamese IME & focus guard)
class_name InputGuards extends RefCounted
static func is_text_input_active(viewport: Viewport) -> bool           # LineEdit/TextEdit focus OR FEATURE_IME-gated ime_get_text()/selection
static func is_screen_reader_active() -> bool                          # DisplayServer.accessibility_screen_reader_active() == 1 (never truthiness!)
static func should_increase_contrast() -> bool                         # DisplayServer.accessibility_should_increase_contrast() == 1
static func should_reduce_animation() -> bool                          # DisplayServer.accessibility_should_reduce_animation() == 1
```

### Implementation Guidelines
- Code in `src/ui/` **must** route 100% of player-facing string lookups through `loc.t()` / `loc.tn()` (or `loc.resolve_data()` / `loc.fmt.*`); `src/ui/` **must never** call bare `tr()`, `tr_n()`, or `TranslationServer.translate()` directly (enforced by `tools/l10n/lint_strings.py` in Phase L2).
- Catalog loaders **must** load `.po` (or optional `.mo`) files directly via `ResourceLoader.load() as Translation` into a dedicated `TranslationDomain`; code **must never** call `OptimizedTranslation.generate()` on project catalogs (drops `msgctxt` in Godot 4.7.1, Probe #5).
- `Loc` and `LocaleFormat` **must** remain dependency-injected `RefCounted` objects created at UI root (`MapScreen`) and passed to windows/widgets/builders; code **must never** register `Loc` as a global Godot Autoload singleton.
- Tier-2 bulk prose overlays **must** reside exclusively under `assets/data/l10n/<locale>/<domain>.json` (`schema_version: 1`) and **must never** be added to `DataRegistry._files` or serialized into `data.bin` (`0`-byte delta invariant, `ADR-0012`).
- Code **must never** rename or translate dictionary keys in `assets/data/combat_effects.json` (`474` keys) or `assets/data/ui_hud.json:fight_screen.effect_icons` (`168` mappings).
- Code in `src/` **must never** contain 2-branch locale switches (`if locale == "vi"` / `if locale.begins_with("vi")`); all locale-varying behavior **must** be read from `assets/data/l10n_config.json:locale_profiles`.
- `PlayerSettings` **must** dynamically receive `l10n_config.json:enabled_locales` before `_clamp()` evaluates `"locale"`; `ui_windows.json:settings.locale` **must never** duplicate a static `options` array.
- Locale switches **must** be blocked with `loc.t("err.busy.season_resolving")` while `BackgroundCall` has an active job (`ADR-0006` D6) and **must never** mutate `WorldDB` or consume any draw from `session.rng` (`ADR-0002`).
- `src/core/text_norm.gd` (`TextNorm`) **must** remain pure Foundation with zero gameplay, `WorldDB`, `GameData`, or UI imports; `src/ui/` **must never** reference `WorldDB` directly (`"WorldDB"` added to `ui_frontend_rule_test.gd` `BANNED_NAMES`).
- `TextNorm.safe_slot_stem()` **must** clamp `max_bytes >= 16` and run truncation + trailing-`_` trimming **before** checking the 22 Windows reserved DOS device names (`CON`, `PRN`, `AUX`, `NUL`, `COM1–9`, `LPT1–9`).
- AccessKit live-region controls **must** set `Control.accessibility_live` using `AccessibilityServer.AccessibilityLiveMode` (`AccessibilityServer.LIVE_POLITE`, never deprecated `DisplayServer.AccessibilityLiveMode`).
- Every call to `DisplayServer.accessibility_should_increase_contrast()`, `accessibility_should_reduce_animation()`, `accessibility_should_reduce_transparency()`, or `accessibility_screen_reader_active()` **must** compare explicitly against `== 1` and **must never** test GDScript truthiness (`-1` is truthy!).
- Every call to `DisplayServer.ime_get_text()` or `DisplayServer.ime_get_selection()` **must** be guarded by `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):` to prevent engine `ERROR` logs in headless CI and unsupported platforms.
- `export_presets.cfg` `[preset.1]` `"Windows Desktop"` **must** retain `*.po, *.mo, *.json, *.otf, *.ttf` in `include_filter` and exclude `reports/*, docs/*, addons/gdUnit4/*` alongside dev/test directories in `exclude_filter`.
- `#36` Debug Terminal (`src/debug_terminal/`) and `#33` Balance Harness (`tools/balance/`) **must** remain unlocalized dev-only surfaces (with `autoplay.gd:230-235` reading structured `out.chance` and `terminal_app.gd:441-450` styling via structured tags).

## Alternatives Considered

### Alternative 1: Compile `.po` Catalogs via `OptimizedTranslation.generate()` (or Godot CSV Translations)
- **Description**: Convert `.po` files into `.translation` (`OptimizedTranslation`) binary resources at build time, or store Tier-1 UI strings in Godot 4.6 CSV translation spreadsheets (`breaking-changes.md:59`).
- **Pros**: Compact binary hash lookup (`OptimizedTranslation`) or single-spreadsheet editing (CSV).
- **Cons**: Empirical Godot 4.7.1 Probe #5 proved `OptimizedTranslation.generate()` **drops every `msgctxt` contextualized message and contextualized plural** (`WARNING: OptimizedTranslation does not support context`), breaking collision-pair disambiguation (`C6`, `C8`, `tight_hud`/`rich_header`). Meanwhile, CSV produces unreadable multiline git diffs for cultivation prose, lacks Poedit/Weblate translator comment workflows, and lacks explicit gettext `Plural-Forms` headers.
- **Rejection Reason**: `OptimizedTranslation` causes silent data loss on `msgctxt` in 4.7.1; raw `.po` (and optional `.mo`, which preserves `msgctxt` and `msgid_plural` identically) provides full feature parity and industry-standard translator tooling.

### Alternative 2: Global Autoload Singleton (`Loc` Autoload) + Bare `tr()` Calls in `src/ui/`
- **Description**: Register `Loc` as a `project.godot` Autoload singleton (or rely directly on `Node.tr()` / `TranslationServer.translate()` in `src/ui/`).
- **Pros**: Shorter call sites without passing `loc` into windows and widgets; matches Godot's stock UI tutorial (`modules/ui.md:80`).
- **Cons**: Violates `AGENTS.md` ("All public methods must be unit-testable — dependency injection over singletons"); bare `tr()` bypasses uniform `"[MISSING:<key>]"` sentinels, single-pass `{token}` formatting, float-safe plural indices (`1.4 seasons away`), and BBCode-safe `««...»»` `en_PSEUDO` expansion; global `TranslationServer` mutation leaks locale state across parallel GdUnit4 unit tests.
- **Rejection Reason**: Author Ruling A4 Option A mandates `100%` `Loc.t()`/`Loc.tn()` routing in `src/ui/`, and dependency injection into `MapScreen` / windows / unit tests eliminates global test pollution.

### Alternative 3: Inline Multi-Locale Fields Inside `assets/data/*.json`
- **Description**: Store `name_vi`, `name_en`, `name_zh_cn`, `name_zh_tw`, `desc_vi`, `desc_en`, etc., directly inside the `67` top-level files in `assets/data/*.json`.
- **Pros**: One file per domain; no separate overlay loader.
- **Cons**: Inflates `DataRegistry._files` (`12.36 MiB` baseline) and Power Rankings `data.bin` (`16.55 MB` snapshot budget) by `2–4×` as locales grow; slows headless rating workers (`ADR-0003` D13) and `#33` balance runs with prose they never read; creates merge conflicts between balance tuning edits and translator updates.
- **Rejection Reason**: Violates the `0`-byte `data.bin` exclusion invariant (`localization.md` Rule 6, `ADR-0012`) and couples translator workflows to simulation data files.

### Alternative 4: Native C++ / GDExtension ICU Wrapper for UTF-8 NFC Normalization
- **Description**: Ship a GDExtension wrapping ICU (`icu4c`) to perform full Unicode NFC normalization and case folding in `TextNorm`.
- **Pros**: Covers every Unicode script globally beyond Vietnamese/Latin.
- **Cons**: Introduces a C++ toolchain, cross-platform binary packaging, export template signing/bundling overhead, and `>= 10–25 MB` ICU data tables solely to normalize 132 precomposed Vietnamese accented vowels + common Latin combining marks; complicates headless CI on Windows/Linux.
- **Rejection Reason**: Pure-GDScript table-driven NFC in `src/core/text_norm.gd` is ~120 lines, deterministic, zero-dependency, fast (`O(n)` with ASCII fast path), and covers 100% of project locales (`vi`, `en`, `zh_CN`, `zh_TW`).

## Consequences

### Positive
- **Zero silent `msgctxt` loss:** Avoiding `OptimizedTranslation` and loading `.po`/`.mo` directly into a dedicated `TranslationDomain` preserves every contextualized message and plural rule on Godot 4.7.1.
- **Zero simulation or snapshot overhead:** Tier-2 overlays stay completely outside `DataRegistry._files` and `data.bin` (`0` bytes added to `16.55 MB`), with `0` `WorldDB` writes and `0` `session.rng` draws on lookup or locale switch.
- **Clean unit testability and layering:** Dependency-injected `Loc` + `LocaleFormat` with isolated `TranslationDomain` runs cleanly in parallel headless GdUnit4 tests; Foundation `TextNorm` eliminates all `19` UI `WorldDB.fold()` leaks (`8` scripts), unblocking `"WorldDB"` in `ui_frontend_rule_test.gd` and giving `ADR-0011` a single canonical `safe_slot_stem()`.
- **Zero-refactor CJK scaling:** Adding `zh_CN` or `zh_TW` post-launch requires only dropping `.po` + `assets/data/l10n/<locale>/*.json` and appending the locale code to `l10n_config.json:enabled_locales` — zero GDScript or `ui_windows.json` edits.
- **Crash-free headless CI & resilient Windows input:** Feature-gating `DisplayServer.ime_get_text()`, testing tri-state `int == 1` on AccessKit queries, and pairing `LineEdit`/`TextEdit` focus checks with `FEATURE_IME` preedit checks eliminate headless error spam and protect Unikey/EVKey Telex typing.
- **Leaner release `.pck`:** Adding `reports/*, docs/*, addons/gdUnit4/*` to `export_presets.cfg` `[preset.1]` `exclude_filter` locally saved `210.37 MB` (`export-probe-2026-11-29.md` §4 addendum) while guaranteeing all `.po`/`.mo`, sidecar `.json`, and subset font assets ship cleanly.

### Negative
- **Constructor/wiring boilerplate:** Passing `loc: Loc` into `WindowHost`, `FullScreenHost`, HUD widgets, and tooltip builders adds an explicit dependency parameter compared to an Autoload.
- **Phase L2 migration volume:** Migrating `1,754+` existing `tr()` calls in `src/ui/` to `loc.t()` / `loc.tn()` semantic dot-keys is a substantial mechanical pass (mitigated by `tools/l10n/lint_strings.py`).
- **Maintained pure-GDScript NFC table:** `TextNorm.to_nfc()` covers Vietnamese and common Latin combining marks rather than arbitrary non-target scripts (acceptable because target locales are `vi`, `en`, `zh_CN`, `zh_TW`).
- **Runtime `.po` parse cost on locale load:** Loading text `.po` directly is slightly slower than binary `.mo`, though negligible for ~2,000 UI entries; switching to compiled `.mo` at release remains a zero-API-change drop-in if ever needed.

## Risks
- **Windows screen-reader live-region quirks (NVDA vs. Narrator):** `AccessibilityServer.LIVE_POLITE` behavior on hidden/off-screen labels varies across screen readers and was verified only for API/enum validity headlessly in Probe #4. *Mitigation:* Verify live on Windows desktop with NVDA and Narrator as a **Phase C / Pre-Production & Release QA Validation Gate** (user ruling A2, paired with `ADR-0005`); ensure the live-region node stays `visible = true` inside the tree (clipped/transparent `1×1`) rather than `visible = false` so AccessKit includes it in the accessibility tree.
- **Windows Unikey/EVKey synthetic `Backspace` bypassing TSF preedit:** Unikey and EVKey do not populate `DisplayServer.ime_get_text()`. *Mitigation:* `InputGuards.is_text_input_active()` treats `LineEdit`/`TextEdit` focus as the primary unconditional hotkey suppressor, with `FEATURE_IME`-gated `ime_get_text()` as secondary defense for OS TSF IMEs.
- **CJK subset font missing a newly authored `name_han` character:** If a future content pass adds an obscure Hán tự absent from the Launch `<= 4.0 MB` subset, tofu (`□`) could reappear. *Mitigation:* `tools/asset-pipeline/ui/font_check.gd` scans 100% of `name_han` fields, `.po` catalogs, and overlays in CI and fails the build if `G_tofu > 0`, prompting a `pyftsubset` rebuild.
- **Stale cached text across live locale switch:** `GameSession._read_cache`, `WikiData`, `ResourceBox.resource_name`, locked `TooltipLayer` panels, or queued toasts could display the previous locale after switching. *Mitigation:* All caches subscribe to `loc.locale_changed` (or store semantic `(key, params)` tuples), verified by `AC-L10N-12`.
- **Accidental `OptimizedTranslation` re-introduction in export pipeline:** A future contributor importing `.po` via Godot editor settings as `.translation` could silently strip `msgctxt`. *Mitigation:* CI check verifies zero `.translation` (`OptimizedTranslation`) artifacts under `assets/l10n/` and unit tests assert `msgctxt` collision pairs (`"realm_layer"` vs `"tech_layer"`, `"sect_rank"` vs `"item_provenance"`) resolve to distinct strings.

## GDD Requirements Addressed

| GDD System | Requirement | How This ADR Addresses It |
|------------|-------------|--------------------------|
| `design/gdd/localization.md` (`#34`, `TR-ui-001`) | Rules 1–2 & F6: Launch `vi`/`en`, zero-refactor `zh_CN`/`zh_TW`, `<= 4.0 MB` CJK + `< 50 KB` symbol fallback, italic wiring, two-sided `[1.35×, 1.55×]` diacritic line-height | `l10n_config.json` single SSOT, `RosewoodTheme` fallback & italic wiring + Cormorant `line_spacing`, `[preset.1]` `.pck` font packaging, extended `font_check.gd` |
| `design/gdd/localization.md` (`#34`) | Rules 3–6, F1, Author Ruling A4: Two-tier `.po` + Tier-2 JSON overlays, `100% Loc.t()`/`Loc.tn()` in `src/ui/`, `msgctxt` collision guards, `0`-byte `data.bin` exclusion, `combat_effects.json` key immutability | Direct `.po`/`.mo` `Translation` loading in `TranslationDomain` (`OptimizedTranslation` banned), lazy `assets/data/l10n/` outside `DataRegistry._files`, DI `Loc` service, `lint_strings.py` + `lint_glossary.py` |
| `design/gdd/localization.md` (`#34`) & `design/gdd/quests.md` (`#31`, `TR-quests-001`) | Rule 7: Multi-stage frozen quest brief re-rendering `(template_id, offer_variant_idx, stages[i].text_variant_idx, bound_params)` + chronicle `event.data.id` / `(text_key, text_params)` with legacy fallback | `Loc.render_quest()` and `Loc.render_chronicle()` re-render at presentation time without regenerating or mutating frozen save records |
| `design/gdd/localization.md` (`#34`) & `design/ux/game-menu.md:265` | Rule 8: Single `enabled_locales` SSOT, first-launch OS detection, `< 50 ms` live instant locale switch, `ADR-0006` busy guard, `0` sim/RNG mutation | Dynamic option injection into `PlayerSettings` before `_clamp()`, `Loc.set_locale()` -> `locale_changed` refresh pipeline, `BackgroundCall` busy check |
| `design/gdd/localization.md` (`#34`) & `design/gdd/market.md` (`#20`) | Rules 11–12, F2–F3: Unified `LocaleFormat` (`short_tiers`, `#20` F5 `decompose_lt`, ordinals, calendar, `GameData` 5 helpers, `Breakdown._fmt`), `+40%` budget, `««...»»` `en_PSEUDO`, Vietnamese IME & `Esc` safety | `LocaleFormat` owned by `Loc`, pre-substitution BBCode-safe `en_PSEUDO`, `InputGuards` focus + `FEATURE_IME`-gated `ime_get_text()` + `Esc` blur |
| `design/gdd/world-database.md` (`#3` OQ `#6`), `deterministic-sim-core.md` (`#2` Rule 2), `save-load.md` (`#5` `AC-SL-03b`/`22`) | Rule 13 & F5: Extract `WorldDB.fold()`, UTF-8 NFC for `RngUtils.stable_hash()`, Windows reserved-name safe slot stem `<= 64` bytes, ban `"WorldDB"` in `src/ui/` | Neutral Foundation `src/core/text_norm.gd` (`TextNorm.to_nfc()`, `fold()`, `safe_slot_stem()`), 1-line `WorldDB.fold()` wrapper, `"WorldDB"` in `ui_frontend_rule_test.gd` |
| `design/accessibility-requirements.md` (`TR-ui-001`) | Screen-reader announcements on locale switch & startup notices, contrast/motion OS queries, AccessKit localized names | `AccessibilityServer.LIVE_POLITE` live-region node, `ResourceBox.set_resource_name()`, tri-state `== 1` `DisplayServer.accessibility_*()` helpers |

## Performance Implications
- **CPU**: `Loc.t()` / `Loc.tn()` performs one `TranslationDomain` hash lookup plus a single-pass `{token}` scan (`< 0.02 ms` per string, invoked on UI refresh/build rather than every frame). `TextNorm.to_nfc()` and `TextNorm.fold()` take an `O(n)` ASCII fast path and `O(n)` dictionary lookup for Vietnamese text (`< 0.05 ms` per query). Zero CPU impact on combat, worldgen, living-world ticks, or rating workers.
- **Memory**: Loaded `.po` Tier-1 catalog for one active locale (~2,000 keys) occupies `< 1.5 MB` RAM; lazy Tier-2 overlays for the active locale occupy `~1.5–4.0 MB` RAM when all P0+P1 domains are visited (previous locale's overlay cache is cleared on switch). Bundled CJK subset font adds `<= 4.0 MB` on disk/memory (`< 50 KB` for optional symbol subset). `data.bin` rating-worker snapshot increases by exactly `0` bytes (`<= 16.55 MB` preserved).
- **Load Time**: Startup loads one Tier-1 `.po` catalog (`< 15 ms` for ~2,000 keys) and `l10n_config.json` (`< 2 ms`); Tier-2 overlays load lazily per domain on demand. Live locale switch clears and rebinds active caches in `< 50 ms` (`AC-L10N-12`). The updated `[preset.1]` `exclude_filter` locally saved `210.37 MB` on `TenThousandDaos.pck` (`export-probe-2026-11-29.md` §4 addendum).
- **Network**: None (100% offline local catalogs and sidecars).

## Migration Plan
1. **Phase L1 (Foundation, Fonts, Packaging, & CI Gate — unlocks `ADR-0011` and `ADR-0006` `"WorldDB"` ban):**
   - Implement `src/core/text_norm.gd` (`TextNorm.to_nfc()`, `fold()`, `safe_slot_stem()`); convert `WorldDB.fold()` to a 1-line wrapper; migrate all `19` UI lines (`8` scripts) to `TextNorm.fold()`; add `"WorldDB"` to `tests/integration/ui/ui_frontend_rule_test.gd` `BANNED_NAMES`; wire `SaveStore` and `GameMenu.slot_name()`.
   - Add `assets/data/l10n_config.json` (`schema_version: 1`), `assets/data/glossary.json` (`schema_version: 1`), and `"schema_version": 1` on `ui_terms.json` and `combat_effects.json`.
   - Implement `Loc` (`src/ui/l10n/loc.gd`), `LocaleFormat` (`src/ui/l10n/locale_format.gd`), and `InputGuards` (`src/ui/input/input_guards.gd`); inject `enabled_locales` into `PlayerSettings` before `_clamp()` with first-launch OS detection; mount the `AccessibilityServer.LIVE_POLITE` live region on `MapScreen`.
   - Bundle OFL CJK serif subset (`<= 4.0 MB`) and resolve `tie_kinds` / `24` `src/ui/` symbols (icons + optional `< 50 KB` symbol subset); update `RosewoodTheme` (`fallbacks`, `italics_font`, `bold_italics_font`, Cormorant `line_spacing`); extend `tools/asset-pipeline/ui/font_check.gd`; preserve and track in git the updated `export_presets.cfg` `[preset.1]` `exclude_filter` (already excluding `reports/*, docs/*, addons/gdUnit4/*` locally, saving `210.37 MB` per `export-probe-2026-11-29.md` §4 addendum).
   - Ship `tools/l10n/` (`sync_glossary.py`, `lint_strings.py`, `lint_glossary.py`) and land `#33` `autoplay.gd:230-235` + `#36` `terminal_app.gd:441-450` / `terminal_views.gd:382` decoupling fixes.
2. **Phase L2 (Alpha Gate — 100% `Loc.t()` / `Loc.tn()` Migration & P0 Catalogs):**
   - Migrate all `1,754+` `tr()` sites and unwrapped `src/ui/` strings to `loc.t()` / `loc.tn()` and enable the CI ban on bare `tr()` / `tr_n()` / `TranslationServer.translate()` in `src/ui/`.
   - Relocate `GameData`'s `5` display helpers and UI `Breakdown._fmt` calls to `LocaleFormat`; sync `ui_hud.json:7` `resource_box_width_compact: 100 -> 112` and add `ResourceBox.set_resource_name()`; complete 100% P0 `vi`/`en` `.po` and Tier-2 overlays.
3. **Phase L3 (Dialogue Register, Frozen Saves, `en_PSEUDO`, & IME Hardening):**
   - Ship 12-row locale-keyed `DialogueVoice` `address_table`, localized `_default_tokens()`, and sentence-boundary `_capitalize_start()`.
   - Persist multi-stage `(template_id, offer_variant_idx, stages[i].text_variant_idx, bound_params)` + retained fallbacks on frozen quests (`TR-quests-001`) and `(text_key, text_params)` / `event.data.id` on chronicle events.
   - Activate `««...»»` `en_PSEUDO` layout sweep (`+40%` at `1280×720` and `1920×1080 @ 150%`) and wire `InputGuards` across all `LineEdit`/`TextEdit` + `Esc` handlers.
4. **Phase L4 (Launch P1 Lore & Post-Launch `zh_CN`/`zh_TW`):**
   - Complete 100% P1 lore overlays and rewrite bare Hán-Việt realms in `world_history.json:text_en` to Tier-2 English; validate zero-refactor `zh_TW` smoke fixture.

## Validation Criteria
- **Automated Unit & Integration Suites (GdUnit4 + `tools/l10n/` CI):**
  - `TextNorm` unit tests: NFD == NFC (`RngUtils.stable_hash()` parity), 67-entry `fold()`, `safe_slot_stem()` truncate-before-`RESERVED` (`"Còn"` → `"slot_con"`, `"con_abc"` under truncation, `<= 64` bytes), and `ui_frontend_rule_test.gd` passing with `"WorldDB"` in `BANNED_NAMES` (`AC-L10N-04`).
  - `Loc` & `LocaleFormat` unit tests (isolated `TranslationDomain`, zero global `TranslationServer` mutation): `.po` and `.mo` runtime load with `msgctxt` collision pairs intact (and a negative assertion ensuring no `OptimizedTranslation` is used), float plural `1.4`, single-pass `{token}` safety, `strict_missing_markers` toggle, `««...»»` `en_PSEUDO` BBCode/link/name preservation, `short_tiers` (`en`/`vi`/`zh`), `#20` F5 `decompose_lt`, ordinals, calendar, and `TR-quests-001` frozen quest + legacy save round-trip (`AC-L10N-01`, `08`, `09`, `10`, `14`, `15`).
  - `DataRegistry` / `RatingWorkerPool` integration test verifying `0`-byte `data.bin` delta with populated `assets/data/l10n/` (`AC-L10N-06`).
  - `InputGuards` & AccessKit headless test verifying `0` engine `ERROR` logs when `FEATURE_IME` is `false` and exact `== 1` tri-state handling returning `false` on `-1` in headless mode (`AC-L10N-16`, Probe #4).
  - Headless `tools/asset-pipeline/ui/font_check.gd` passing `146/146` Vietnamese letters, `G_tofu == 0`, equal `tnum` widths, and `1.35 <= H_diacritic_ratio <= 1.55` with zero bbox clipping (`AC-L10N-02`, `03`).
  - CI linters `lint_strings.py` (0 bare `tr()` in `src/ui/`, 0 2-branch switches, 100% P0/P1 coverage) and `lint_glossary.py` (`K_collision == 0` across `C1–C10`, immutable `combat_effects.json` & `effect_icons` keys; `AC-L10N-05`, `11`, `17`).
- **Visual & Live-Switch Integration (`production/qa/evidence/`):**
  - Retained screenshots at `1280×720` (`100%`) and `1920×1080` (`150%`) under `vi`, `en`, and `--locale=en_PSEUDO` verifying zero tofu, italics, `112 px` compact `ResourceBox`, and zero `+40%` clipping (`AC-L10N-18`, `19`).
  - Live switch integration test confirming `< 50 ms` overlay swap, locked-tooltip/event-card survival, `ADR-0002` bitwise save/RNG invariance, and `BackgroundCall` busy refusal (`AC-L10N-12`).
- **Phase C / Pre-Production & Release QA Validation Gates (User Ruling A2, 2026-11-29 — tracked as Phase C / Pre-Production & Release QA gates rather than blocking Technical Setup acceptance):**
  1. Exported release `.pck` (`build/windows/TenThousandDaos.exe`) smoke run verifying `.po`/`.mo`, `assets/data/l10n/`, and CJK/symbol subset fonts load cleanly with the updated `exclude_filter` (`reports/*, docs/*, addons/gdUnit4/*` already applied locally, `210.37 MB` saved).
  2. Live Windows desktop verification of `AccessibilityServer.LIVE_POLITE` announcements with NVDA or Narrator (paired with `ADR-0005`) and live Telex/Unikey/EVKey IME + `Esc` focus verification.

## Related
- **Upstream / Peer ADRs:** `docs/architecture/adr-0002-random-streams.md`, `docs/architecture/adr-0005-tooltip-layer.md`, `docs/architecture/adr-0006-game-session-facade.md`, `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md`, `docs/architecture/adr-0012-data-driven-config-and-registry.md`
- **Architecture & Traceability:** `docs/architecture/architecture.md` (Required ADR #9), `docs/architecture/tr-registry.yaml` (`TR-ui-001`, `TR-quests-001`)
- **Empirical Evidence:** `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md` (Probes #4 & #5), `production/qa/evidence/tech-setup/export-probe-2026-11-29.md`
- **Design Documents:** `design/gdd/localization.md`, `design/gdd/quests.md`, `design/gdd/save-load.md`, `design/gdd/world-database.md`, `design/gdd/data-driven-config.md`, `design/gdd/deterministic-sim-core.md`, `design/gdd/market.md`, `design/accessibility-requirements.md`, `design/ux/hud.md`, `design/ux/person.md`, `design/ux/game-menu.md`
