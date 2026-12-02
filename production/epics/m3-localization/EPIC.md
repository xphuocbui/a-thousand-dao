# Epic: Localization & Hán-Việt Glossary (Bản Địa Hóa & Từ Điển Hán-Việt)

> **Milestone**: M3 (Localization, Audio & Scoped Alpha `#39` The Way)
> **Layer**: Foundation *(Foundation `TextNorm` + Presentation `Loc` / `LocaleFormat`, Tier-1 `.po`/`.mo`, Tier-2 lazy overlays)*
> **GDD**: `design/gdd/localization.md` (`#34`, Approved 2026-11-29)
> **UX Spec**: Cross-cutting across `design/ux/hud.md`, `design/ux/game-menu.md`, `design/ux/person.md`, `design/accessibility-requirements.md`
> **Architecture Module**: Foundation `TextNorm` & Presentation Localization (`src/core/text_norm.gd`, `src/ui/l10n/loc.gd`, `locale_format.gd`, `src/ui/theme/rosewood_theme.gd`, `assets/l10n/`, `assets/data/l10n/`, `tools/l10n/`)
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-12-02`)
> **Status**: Done (2026-12-02)
> **Stories**: 6 stories (6 Done, 0 Ready, 0 Blocked)

## Overview

Delivers **Phases L1–L4** of *Localization & Hán-Việt Glossary (`#34`)*, shipping full **Vietnamese (`vi`)** and **English (`en`)** P0 UI/Guidance/Core data localization with live mid-save switching (`< 50 ms`, zero simulation or RNG side effects) while wiring zero-refactor `zh_CN`/`zh_TW` pipeline readiness. **Phase L1** constructs `Loc` and `LocaleFormat` at `MapScreen` and injects them via DI (zero Autoloads), establishes `assets/data/l10n_config.json` (single `enabled_locales` SSOT, zero 2-branch `if locale == "vi"` switches) and `assets/data/glossary.json` (5-tier Hán-Việt taxonomy + 10 canonical collision pairs), migrates `#1` OQ `#4` display helpers and `#2` `Breakdown._fmt` to `LocaleFormat`, replaces uncovered `ui_windows.json:tie_kinds` and `24` `src/ui/` symbols/emojis with dark-tile icons / `< 50 KB` symbol subset + `<= 4.0 MB` OFL CJK serif subset + `literata_italic_vf.ttf` wiring in `RosewoodTheme`, and implements **`W9`** deterministic short-hash suffixing in `TextNorm.safe_slot_stem()` so distinct non-ASCII/CJK slot names never collapse to `"save"`.

**Phase L2** syncs `ui_hud.json:7` (`100 → 112 px`), externalizes 100% of `src/ui/` strings into Tier-1 Gettext `.po`/`.mo` catalogs loaded directly via `ResourceLoader.load() as Translation` into an isolated `TranslationDomain` (`&"game_ui"`, strictly forbidding `OptimizedTranslation` per `ADR-0010`), routes all calls through `loc.t()`/`loc.tn()` (banning bare `tr()`), verifies `en_PSEUDO` `+40%` expansion (`0` clipped labels), enables live `PlayerSettings.locale` `vi ↔ en` switching (blocked while `BackgroundCall` is busy), implements **`W8`** typed `{year, season, realm_index, stage}` in `meta/<slot>.json` for `GameMenu` Load list re-render, and completes Windows desktop AccessKit (NVDA/Narrator `LIVE_POLITE`, tri-state `== 1` queries) + Telex/Unikey/EVKey IME (`FEATURE_IME` guard + `Esc` focus) QA. **Phase L3** adds lazy Tier-2 JSON sidecar overlays (`assets/data/l10n/<locale>/`, strictly excluded from `DataRegistry._files` and `data.bin`), `meta_achievements` P0 overlay, `DialogueVoice` 12-row `address_table`, `#31` Quests frozen `(template_id, variant_idx, bound_params)` re-rendering (`TR-quests-001`), and **`W10`** runtime `text_key` + typed `text_params` alongside fallback `text` on `WorldTicker`/`EventResolver` `db.log_event()` calls so News logs and `{history}` dialogue re-render cleanly across locale switches. **Phase L4** delivers `tools/l10n/` CI completeness, `G_tofu == 0`, `C1–C10` collision, and `1.35–1.55×` (`~1.40×`) diacritic line-height gates, plus `world_history.json:text_en` Tier-2 realm cleanup.

### Explicit Non-Goals / Phase D Deferrals
- **Full `zh_CN` / `zh_TW` copy translation & post-Alpha P1 lore translation pass** stays deferred to **Phase D** once `vi`/`en` text freezes (M3 verifies the zero-refactor pipeline hook, `name_han` CJK fallback subset, and `W9` slot collision safety).
- **`#36` Debug Terminal and `#33` Balance Simulation Harness** remain permanently unlocalized dev tools.
- **Audio voice-over / localized audio banks** are out of scope.

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|------------------|-------------|
| `ADR-0002: Random Streams` | Live locale switching (`vi ↔ en`) and NFC hashing consume `0` `session.rng` draws and never mutate simulation state. | LOW |
| `ADR-0005: Tooltip Layer` | Validates Godot 4.7.1 `AccessibilityServer.AccessibilityLiveMode`, tri-state `== 1` `DisplayServer.accessibility_*()` queries, and `Esc` routing with Vietnamese IME active. | HIGH |
| `ADR-0006: GameSession Facade & Frontend Rule` | Blocks live locale switches during active `BackgroundCall` jobs, keeps `TextNorm` in Foundation (closing `WorldDB.fold()` UI leaks), and never adds `Loc` imports to `src/gameplay/`. | MEDIUM |
| `ADR-0010: String Externalization, Localization & TextNorm` | Mandates DI `Loc`/`LocaleFormat` (no Autoload), direct `.po`/`.mo` loading into `TranslationDomain` (forbidding `OptimizedTranslation` and `TranslationPO`), lazy Tier-2 overlays, `TextNorm`, CJK/symbol typography fallbacks, `FEATURE_IME` guards, and `.pck` export filters (`*.po, *.mo`). | HIGH |
| `ADR-0011: Save Format & WorldDB Persistence` | Persists frozen quest `(template_id, variant_idx, bound_params)` (`TR-quests-001`), chronicle `(text_key, text_params)` (`W10`), and typed `{year, season, realm_index, stage}` in `meta/<slot>.json` (`W8`) with `W9` CJK-safe slot stems. | MEDIUM |
| `ADR-0012: Data-Driven Config & Worker Snapshot Contract` | Keeps `DataRegistry` flat top-level scanning so `assets/data/l10n/<locale>/` contributes strictly `0` bytes to `_files` and `data.bin`; loads `l10n_config.json` and `glossary.json` through frozen `GameData`. | MEDIUM |
| `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract` | Formats all `Breakdown.to_dict().steps` in `src/ui/` through `LocaleFormat` (retiring `Breakdown._fmt()`/`lines()` from UI). | LOW |
| `ADR-0014: World Scale, Tick Order & Simulation Budget` | Populates `text_key` + `text_params` on `WorldTicker` `db.log_event()` calls (`W10`) with negligible tick overhead (`<= 150 ms` mean / `<= 250 ms` p99). | MEDIUM |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| `TR-l10n-001` | Two-tier localization (direct .po/.mo Translation in isolated TranslationDomain without OptimizedTranslation, plus lazy assets/data/l10n overlays excluded from data.bin), dependency-injected Loc/LocaleFormat, pure-GDScript Foundation TextNorm (NFC, fold, safe_slot_stem), and AccessKit/IME guards | `ADR-0010`, `ADR-0012` ✅ |
| `TR-ui-001` | 2D ink-wash UI in Vietnamese, Chinese and English, with accessibility | `ADR-0010`, `ADR-0005`, `ADR-0006`, `ADR-0007` ✅ |
| `TR-ui-002` | One tooltip chain with delay, lock, close grace and depth 5; keyboard open, Tab wrap and Esc routing; accessibility timing settings | `ADR-0005` ✅ |
| `TR-quests-001` | A quest is an authored template with slots; once made, its brief is stored in the save and not regenerated | `ADR-0002`, `ADR-0010`, `ADR-0011` ✅ |
| `TR-config-001` | All runtime reads of assets/data/*.json pass through DataRegistry/GameData with fail-fast startup envelope validation (schema_version >= 1), recursive post-order freeze at session handoff, and pure-JSON atomic data.bin worker snapshots | `ADR-0012` ✅ |
| `TR-save-001` | A save/load round trip is deep-equal for every record kind under JSON-normalized numeric equivalence (including stringified 64-bit seeds and RNG state) | `ADR-0011`, `ADR-0002`, `ADR-0012` ✅ |
| `TR-save-004` | Crash-safe Windows backup-swap (.tmp to .swap to target) slot persistence with 64 MiB read cap, <= 25 MiB snapshot and <= 2.0 s p95 off-main-thread save/load, rolling autosave, slot deletion, and validated 4-key frontend block | `ADR-0011`, `ADR-0006` ✅ |
| `TR-sim-001` | Everything is deterministic from the seed: the same seed and actions give the same life | `ADR-0002`, `ADR-0006`, `ADR-0011`, `ADR-0012`, `ADR-0014` ✅ |

## Owned Scenario Warnings

| Warning | Owner | Resolution & Verification Hook |
|---------|-------|--------------------------------|
| **W8** | `gameplay-programmer` & `localization-lead` | Persist raw typed `{year, season, realm_index, stage}` in `meta/<slot>.json` alongside fallback display strings so `GameMenu` Load list re-renders cleanly on mid-save locale switches. Verified via GdUnit4 live-switch integration test. |
| **W9** | `localization-lead` & `gameplay-programmer` | Append deterministic short hash suffix in `TextNorm.safe_slot_stem()` when non-ASCII non-Vietnamese text (e.g., CJK) would collapse to `"save"`, preventing `zh_CN`/`zh_TW` slot collisions. Verified via GdUnit4 unit test. |
| **W10** | `gameplay-programmer` & `localization-lead` | Populate `text_key` + typed `text_params` alongside fallback `text` on runtime `WorldTicker` / `EventResolver` `db.log_event()` calls so News logs and `{history}` NPC dialogue re-render cleanly across `vi ↔ en` locale switches. Verified via GdUnit4 live-switch integration test. |

## Stories

| # | Story | Type | Status | ADR |
|---|-------|------|--------|-----|
| 001 | [`l10n_config.json`, `glossary.json` SSOT, `TextNorm` W9 CJK Slot Safety & Dev-Tool Decoupling](story-001-l10n-config-glossary-ssot-and-text-norm-w9.md) | Logic | Done (`52fd9fb6d`) | ADR-0010, ADR-0012, ADR-0011, ADR-0002 |
| 002 | [Dependency-Injected `Loc` Runtime, `LocaleFormat` & BBCode-Safe `en_PSEUDO` Engine](story-002-loc-runtime-locale-format-and-pseudo-loc.md) | Logic | Done (`d26a1ab66`) | ADR-0010, ADR-0013, ADR-0012, ADR-0002 |
| 003 | [Typography Fallbacks, Zero-Tofu Icon Replacement, Compact Z1 Sync & `font_check.gd`](story-003-typography-fallbacks-icon-replacement-and-font-check.md) | UI | Done (`c2015938c`) | ADR-0010, ADR-0005 |
| 004 | [Tier-1 `.po` Catalogs, 100% `Loc.t()` UI Migration, Live Switch Settings (`W8`), AccessKit & IME Safety](story-004-tier1-po-migration-live-switch-w8-and-ime-a11y.md) | Integration | Done (`e26dc9382`) | ADR-0010, ADR-0005, ADR-0006, ADR-0011, ADR-0013, ADR-0002 |
| 005 | [Tier-2 P0 Overlays, 12-Row `DialogueVoice`, Frozen Quest Re-Render (`TR-quests-001`) & Chronicle `W10`](story-005-tier2-p0-overlays-dialogue-register-quests-and-w10.md) | Integration | Done (`96385996c`) | ADR-0010, ADR-0011, ADR-0012, ADR-0014, ADR-0002 |
| 006 | [Phase L4 P1 Lore & `world_history` Cleanup, `en_PSEUDO` Layout Sweep, CJK Smoke & Release QA](story-006-phase-l4-p1-lore-pseudo-loc-sweep-and-release-qa.md) | UI | Done (`817c2ba04`) | ADR-0010, ADR-0005, ADR-0012 |

## Definition of Done

- [x] Every story implemented, reviewed and closed with `/story-done` (`6/6 Done`, `52fd9fb6d`..`817c2ba04`)
- [x] `tools/l10n/run_l10n_ci.py` passes (`exit 0`): `C_ui(vi/en)=1.0000/1.0000 (2838 keys)`, `C_data_P0(vi/en)=1.0000/1.0000 (4929 recs)`, `C_data_P1(vi/en)=1.0000/1.0000 (6933 recs)`, `G_tofu == 0`, `K_collision == 0`, `H_ratio=[1.4375, 1.5000]`, `bbox_clips == 0`, `world_history_bare_hv == 0/965`, `0` bare `tr()` in `src/ui/`, `data_bin_l10n_bytes == 0`, `preset1_ok=True`
- [x] `python -I tools/run-tests-balanced.py --jobs 4` across all `5` l10n integration tests (including `zero_refactor_cjk_smoke_test.gd`, `W8`, `W9`, `W10`, `TR-quests-001`) + `7` `tests/unit/l10n/` suites: **45 cases across 12 units PASS** (`0` errors/failures/orphans)
- [x] Automated AccessKit & IME/focus/Esc guards PASS; live desktop NVDA/Narrator & Telex/Unikey/EVKey human-sign-off checklist retained in `production/qa/evidence/m3-l10n-pseudo-loc-and-release-qa-evidence.md`
- [x] `en_PSEUDO` (`+40%` expansion) and `vi`/`en` screens verified via run-and-observe with `62` retained screenshots (`production/qa/evidence/m3-l10n-sweep-*.png`), and `[preset.1] "Windows Desktop"` release export (`15,833` packed files, `0` excluded leaks) boots cleanly in `vi` and `en` (`0` errors, `G_tofu == 0`)
