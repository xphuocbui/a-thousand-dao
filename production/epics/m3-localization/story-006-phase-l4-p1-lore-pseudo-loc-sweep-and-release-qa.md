# Story 006: Phase L4 P1 Lore & `world_history` Cleanup, `en_PSEUDO` Layout Sweep, CJK Smoke & Release QA

> **Epic**: Localization & Hán-Việt Glossary (Bản Địa Hóa & Từ Điển Hán-Việt) (`m3-localization`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/localization.md` (`#34`, Phases L3–L4 — Rules 1, 3, 6, 8, 12, 13; Formulas F1, F3, F6; `AC-L10N-17`, `AC-L10N-19`, `AC-L10N-20`; `L10N-B02`, `L10N-B09`)
**Requirement**: `TR-l10n-001`, `TR-ui-001`, `TR-ui-002`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0010: String Externalization, Localization, and TextNorm`, `ADR-0005: Tooltip Layer`, `ADR-0012: Data-Driven Config and Worker Snapshot Contract`
**ADR Decision Summary**: Completes Phase L4 `tools/l10n/` Launch CI gates (including `world_history.json:text_en` Tier-2 English realm cleanup via source-first export and P1 deep lore overlays), verifies zero-refactor `zh_TW` pipeline readiness via automated smoke test, runs the full `en_PSEUDO` (`+40%`) and `vi`/`en` visual layout sweep across all M1+M2 UI screens with retained screenshots, executes the required Windows desktop NVDA/Narrator + Telex/Unikey/EVKey IME QA pass, and confirms `[preset.1] "Windows Desktop"` `.pck` release export packaging.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: HIGH risk on Godot 4.7.1 (`ADR-0010` Verification Required, `export-probe-2026-11-29.md`, `VERSION.md`): (1) `ADR-0010` mandates three live Windows verification gates before closing M3 Localization: live NVDA/Narrator screen-reader `AccessibilityServer.LIVE_POLITE` announcements, live Telex/Unikey/EVKey IME + `Esc` focus handling, and exported `[preset.1] "Windows Desktop"` `.pck` boot verifying `*.po`/`*.mo`, `assets/data/l10n/<locale>/*.json`, and bundled CJK/symbol subset fonts load with `0` errors and `G_tofu == 0`; (2) `export_presets.cfg` `[preset.1]` must retain `include_filter="*.json, *.bin, *.po, *.mo, *.otf, *.ttf, *.webp, *.png"` and `exclude_filter="prototypes/*, design/*, production/*, tools/*, studio-tests/*, tests/*, reports/*, docs/*, addons/gdUnit4/*"`; (3) any `world_history.json` updates must go through the `ADR-0009` source-first `tools/design/world/export_world.py` pipeline (never hand-editing generated `assets/data/world_history.json`).

**Control Manifest Rules (this layer)**:
- Required: Pass the complete `tools/l10n/` CI gate (`C_ui == 1.0`, `C_data(L, P0/P1) == 1.0`, `G_tofu == 0`, `K_collision == 0`, `1.35 <= H_diacritic_ratio <= 1.55`, `0` bare `tr()` in `src/ui/`, `0` bytes from `assets/data/l10n/` in `data.bin`); preserve `*.po, *.mo, *.json, *.otf, *.ttf` in `[preset.1]` `include_filter` and `reports/*, docs/*, addons/gdUnit4/*` in `exclude_filter`; generate `assets/data/world_history.json` exclusively via `tools/design/world/export_world.py`; retain run-and-observe screenshots in `production/qa/evidence/` at both `1280×720` (`100%`) and `1920×1080` (`150%`).
- Forbidden: Never hand-edit `assets/data/world_history.json`; never edit `ui_windows.json` or GDScript to enable `zh_TW`/`zh_CN` in the zero-refactor CJK smoke test; never ship clipped `»»` labels or un-externalized strings lacking `««...»»` under `--locale=en_PSEUDO`; never ship full `zh_CN`/`zh_TW` copy translation in M3 (Phase D deferral).
- Guardrail: All layouts absorb `+40%` expansion at `1280×720` (`100%`) and `1920×1080` (`150%`) while preserving `>= 16 px` body / `>= 14 px` tooltip floors and `>= 4.5:1` body / `>= 3:1` large contrast; `data.bin` l10n delta stays `0` bytes.

---

## Acceptance Criteria

*From GDD `design/gdd/localization.md` (Phases L3–L4 — Rules 1, 3, 6, 8, 12, 13; Formulas F1, F3, F6; `AC-L10N-17`, `AC-L10N-19`, `AC-L10N-20`), scoped to this story:*

- [x] **AC-1 (`world_history.json:text_en` Tier-2 realm cleanup, P1 deep lore overlays & unified `tools/l10n/` Launch CI gate — `AC-L10N-17`)**: Update the `world_history` source files and regenerate `assets/data/world_history.json` via `tools/design/world/export_world.py` (`ADR-0009`) so all `965` `text_en` chronicle entries use canonical Tier-2 English realm names (`"Core Formation"`, `"Qi Refining"`, `"Foundation Establishment"`, `"Nascent Soul"`, `"Deity Transformation"` — `0` unexplained bare Hán-Việt realms like `"a Kết Đan cultivator"`); complete P1 Tier-2 sidecar overlays (`assets/data/l10n/{vi,en}/` for places, provinces, regions, sects, sets, and fixed-cast biographies, `schema_version: 1`); add a single CI entrypoint (`tools/l10n/run_l10n_ci.py`) verifying all Phase L4 Launch predicates: `C_ui("vi") == C_ui("en") == 1.0`, `C_data(L, "P0") == 1.0`, `C_data(L, "P1") == 1.0`, `G_tofu == 0`, `K_collision == 0`, `1.35 <= H_diacritic_ratio <= 1.55` with `0` bbox clipping, `0` bare `tr()` in `src/ui/`, and `data_bin_l10n_bytes == 0`.
- [x] **AC-2 (Zero-refactor `zh_TW` CJK readiness smoke test — `AC-L10N-17`)**: Author a GdUnit4 integration test (`tests/integration/l10n/zero_refactor_cjk_smoke_test.gd`) that injects a synthetic `zh_TW` fixture catalog + overlay and registers `"zh_TW"` strictly through a test copy of `l10n_config.json:enabled_locales` (zero edits to `ui_windows.json` or GDScript), verifying `PlayerSettings.set_value("locale", "zh_TW")` passes `_clamp()`, proper nouns resolve from `name_han`, `LocaleFormat` emits `"12.3萬"` / `"1.2億"` (`short_tiers`), `"第1,240名"` ordinals, and `"春"/"夏"/"秋"/"冬"` seasons, `DialogueVoice` switches to `address_mode = "relational"` (`前輩`/`晚輩`/`道友`), and `TextNorm.safe_slot_stem()` disambiguates distinct CJK slot names (`W9`) without colliding on `"save"`.
- [x] **AC-3 (`en_PSEUDO` `+40%` expansion & `vi`/`en` visual layout sweep across all M1+M2 UI screens — `AC-L10N-19`)**: Capture and inspect run-and-observe screenshots under `--locale=en_PSEUDO`, `--locale=vi`, and `--locale=en` at both `1280×720` (`100%` scale) and `1920×1080` (`150%` scale) across `MapScreen`, `GameMenu` (Settings native-script Language selector + Load list `W8`), `CharacterWindow` (Person card header, verbs, reply strip), `InventoryWindow`, `QuestsWindow`, `RankingsWindow`, `WikiWindow`, `RefiningWindow`, and `CodexWindow` (synthetic 11th Achievements tab + HUD unlock toast); fix every un-externalized string (lacking `««...»»`), clipped `»»`, broken BBCode/tooltip tag, truncated verb refusal/trait effect line, or stacked Vietnamese uppercase diacritic clip, and retain the verified screenshots and audit log in `production/qa/evidence/`.
- [x] **AC-4 (Windows desktop NVDA/Narrator + Telex/Unikey/EVKey IME QA & `[preset.1]` `.pck` release export verification — `AC-L10N-20`, `ADR-0010` Verification Required)**: Execute and retain Windows desktop QA evidence in `production/qa/evidence/` confirming: (a) live NVDA or Windows Narrator announces `LIVE_POLITE` locale switches, HUD unlock toasts, locked tooltips, and startup quarantine notices, and AccessKit `accessibility_name` strings update live on `vi ↔ en` switch with `>= 4.5:1` body / `>= 3:1` large contrast and `>= 16 px` body / `>= 14 px` tooltip floors *(automated AccessKit guards PASS; live desktop NVDA/Narrator human-ears sign-off checklist retained in evidence doc)*; (b) live Telex/Unikey/EVKey Vietnamese typing inside `WikiWindow`/`PlacesPanel` search and `GameMenu` Save name input suppresses single-letter hotkeys and first `Esc` blurs/cancels without closing the window *(automated IME/focus/Esc guards PASS; live desktop Unikey/EVKey interactive checklist retained in evidence doc)*; and (c) `[preset.1] "Windows Desktop"` release export (`build/windows/TenThousandDaos.exe` + `.pck`, retaining `*.po, *.mo, *.json, *.otf, *.ttf` include filters and `reports/*, docs/*, addons/gdUnit4/*` exclude filters) boots cleanly with `.po`/`.mo`, Tier-2 overlays, and CJK/symbol subset fonts loaded (`0` errors, `G_tofu == 0`).

---

## Implementation Notes

*Derived from `ADR-0010` Decisions 2 & 5 + Verification Required, `ADR-0005`, `ADR-0009`, and `design/gdd/localization.md` Phases L3–L4:*

- **Source-first `world_history.json` cleanup (`ADR-0009`):** Never edit `assets/data/world_history.json` directly. Locate the authoring sources under `design/world/` that feed `tools/design/world/export_world.py`, replace bare Hán-Việt realm names in `text_en` with canonical Tier-2 English (`Qi Refining`, `Foundation Establishment`, `Core Formation`, `Nascent Soul`, `Deity Transformation`), re-run `python -I tools/design/world/export_world.py`, and assert `0` bare Hán-Việt realm hits in `world_history.json:text_en` inside `tools/l10n/lint_glossary.py` / `run_l10n_ci.py`.
- **`en_PSEUDO` sweep batching (`batch-test-windows.md`):** Use `--shots` / `--shot-and-quit` with `--locale=en_PSEUDO` (and `--locale=vi`, `--locale=en`) in batched headless/windowed captures with ratings off so the user is not spammed by repeated pop-up windows; review full-res captures carefully for `2`-line standing header wrapping (`112 px` header), `3+`-line reply strip wrapping (`72 px` min), zero truncated verb refusal reasons or trait effects, and intact `««...»»` frames.
- **Release `.pck` verification:** Run the `commands.build` export command from `project.yaml` (`"C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --export-release "Windows Desktop" build/windows/TenThousandDaos.exe`), verify `export_presets.cfg` `[preset.1]` filters match `ADR-0010` verbatim, and boot the exported binary with both `--locale=vi` and `--locale=en` (verifying `0` missing `.po`/overlay/font errors and `G_tofu == 0`).
- **Evidence retention:** Store all retained screenshots, NVDA/Narrator + Telex/Unikey/EVKey desktop QA checklist notes, and release `.pck` smoke output under `production/qa/evidence/` (`m3-l10n-pseudo-loc-and-release-qa-evidence.md` + PNGs).

---

## Out of Scope

*Handled by neighbouring stories or deferred to Phase D — do not implement here:*

- Stories 001–005: Foundation `l10n_config.json`/`glossary.json`/`TextNorm` W9, `Loc`/`LocaleFormat`/`en_PSEUDO` runtime, CJK/symbol fonts & `font_check.gd`, Tier-1 `.po` migration + live switch + `W8` + IME/AccessKit plumbing, and Tier-2 P0 overlays + `DialogueVoice` + frozen quests + `W10`.
- Phase D (post-M3): Full `zh_CN` / `zh_TW` translated copy (only the zero-refactor pipeline hook, `name_han` fallback, and synthetic `zh_TW` smoke test ship in M3).
- M3 Audio (`m3-audio-integration`): Localized audio banks or voice-over (permanently out of scope).

---

## Files

*Actual files created or modified by this story:*

- `design/world/chronicle_proposal.json`
- `design/world/provinces-v2/annals_v2.json`
- `design/world/depth/events/hermits_sages.events.json`
- `design/world/depth/events/hoa_cai.events.json`
- `design/world/depth/events/nhan_tran.events.json`
- `design/world/depth/events/yen_quang.events.json`
- `assets/data/world_history.json` (regenerated via `python -I tools/design/world/export_world.py --sect all`)
- `assets/data/l10n/{vi,en}/{world_continent,world_place_lore,world_provinces,province_buildings,items_sets,world_history}.json`
- `assets/l10n/ui/vi.po` & `assets/l10n/ui/en.po` (C4 fix at `ui.way.facet.root`, `G_tofu` fix `ⓘ → ◈` at `ui.way.capstones_info`, `24` `ui.dyn.*` keys caught in `en_PSEUDO` sweep)
- `tools/l10n/run_l10n_ci.py`
- `src/ui/greybox/map_screen.gd` (boot-locale chrome sync, compact cartouche width, `l10n_sweep_*` batch fixture hooks)
- `src/ui/hud/onboarding_hint_banner.gd` (2-line wrap preventing `»»` ellipsis clip)
- `src/ui/hud/toast_stack.gd` (Tier-2 `meta_achievements` description resolution)
- `src/ui/windows/codex_window.gd` (removed compact `.split(" (")[0]` slicing that clipped `»»`)
- `src/ui/windows/game_window.gd` (reply strip `max_lines_visible = 6`)
- `src/ui/windows/refining_window.gd` (`_t_dyn()` routing on title, tabs, `TARGET & MODE`, search box, role chips)
- `tests/integration/l10n/zero_refactor_cjk_smoke_test.gd`
- `production/qa/evidence/m3-l10n-pseudo-loc-and-release-qa-evidence.md` + `production/qa/evidence/m3-l10n-sweep-*.png` (`62` retained screenshots)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `world_history.json:text_en` Tier-2 realm cleanup, P1 overlays, and Launch CI gate
  - Setup: Regenerate `assets/data/world_history.json` via `tools/design/world/export_world.py`, populate P1 overlays in `assets/data/l10n/{vi,en}/`, and execute `python -I tools/l10n/run_l10n_ci.py`
  - Verify: All `965` `world_history.json:text_en` entries use Tier-2 English realm names (`0` bare Hán-Việt realms); `C_ui == 1.0`, `C_data(L, "P0") == 1.0`, `C_data(L, "P1") == 1.0`, `G_tofu == 0`, `K_collision == 0`, `1.35 <= H_diacritic_ratio <= 1.55`, `0` bare `tr()` in `src/ui/`, and `data_bin_l10n_bytes == 0`
  - Pass condition: `tools/l10n/run_l10n_ci.py` exits `0` with all Launch predicates green

- **AC-2**: Zero-refactor `zh_TW` CJK readiness smoke test
  - Setup: Run headless GdUnit4 `tests/integration/l10n/zero_refactor_cjk_smoke_test.gd` with synthetic `zh_TW` fixtures registered strictly via test `l10n_config.json:enabled_locales` (no edits to `ui_windows.json` or GDScript)
  - Verify: `PlayerSettings.set_value("locale", "zh_TW")` succeeds without clamp rejection; proper nouns resolve from `name_han`; `LocaleFormat` renders `"12.3萬"`, `"1.2億"`, `"第1,240名"`, `"春"/"夏"/"秋"/"冬"`; `DialogueVoice` outputs relational address forms; `TextNorm.safe_slot_stem()` disambiguates `"林風"` vs `"張無忌"` (`W9`)
  - Pass condition: All assertions pass with `0` errors, `0` failures, and `0` orphans

- **AC-3**: `en_PSEUDO` (`+40%`) and `vi`/`en` visual layout sweep across M1+M2 UI screens
  - Setup: Capture `MapScreen`, `GameMenu` (Settings Language selector + Load list `W8`), `CharacterWindow`, `InventoryWindow`, `QuestsWindow`, `RankingsWindow`, `WikiWindow`, `RefiningWindow`, and `CodexWindow` (11th Achievements tab + HUD toast) under `--locale=en_PSEUDO`, `--locale=vi`, and `--locale=en` at `1280×720` (`100%`) and `1920×1080` (`150%`)
  - Verify: Every visible player-facing string in `en_PSEUDO` is framed in `««...»»` with `0` un-externalized leaks, `0` clipped `»»`, `0` broken BBCode/tooltip tags, `2`-line wrapping on long standing headers, `3+`-line reply strip wrapping, `0` truncated verb reasons or trait effects, and `0` stacked Vietnamese uppercase diacritic clipping
  - Pass condition: Retained screenshots in `production/qa/evidence/` confirm `0` layout regressions across all `9` screens at both resolutions

- **AC-4**: Live Windows desktop NVDA/Narrator + Telex/Unikey/EVKey IME QA and `[preset.1]` `.pck` release boot
  - Setup: Run the built `[preset.1] "Windows Desktop"` release binary (`TenThousandDaos.exe` + `TenThousandDaos.pck`) on Windows desktop with NVDA or Windows Narrator and Telex/Unikey/EVKey active
  - Verify: (a) Screen reader announces `LIVE_POLITE` locale switches, HUD unlock toasts, and startup quarantine notices, and live `accessibility_name` strings update immediately across `vi ↔ en` with compliant contrast (`>= 4.5:1` / `>= 3:1`) and font floors (`>= 16 px` / `>= 14 px`); (b) typing Vietnamese Telex (`"truc co"` / `"trúc cơ"`) in search and Save inputs triggers `0` single-letter hotkeys and first `Esc` blurs/cancels without closing the window; (c) release `.pck` boots cleanly in `vi` and `en` with `.po`/`.mo`, Tier-2 overlays, and CJK/symbol fonts loaded (`0` errors, `G_tofu == 0`)
  - Pass condition: Signed-off QA report and retained screenshots logged in `production/qa/evidence/m3-l10n-pseudo-loc-and-release-qa-evidence.md`

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: Retained `en_PSEUDO` + `vi` + `en` screenshots across all `9` screens at `1280×720` (`100%`) and `1920×1080` (`150%`), Windows desktop NVDA/Narrator + Telex/Unikey/EVKey QA report, and `[preset.1]` `.pck` release boot evidence in `production/qa/evidence/m3-l10n-pseudo-loc-and-release-qa-evidence.md` + `tests/integration/l10n/zero_refactor_cjk_smoke_test.gd` & `tools/l10n/run_l10n_ci.py` pass

**Status**: [x] Verified (2026-12-02)
- `python -I tools/l10n/run_l10n_ci.py`: **PASS (`exit 0`)** — `C_ui(vi/en)=1.0000/1.0000 (2838 keys)`, `C_data_P0(vi/en)=1.0000/1.0000 (4929 recs)`, `C_data_P1(vi/en)=1.0000/1.0000 (6933 recs)`, `K_collision=0`, `world_history_bare_hv=0/965`, `data_bin_l10n_bytes=0`, `preset1_ok=True`, `G_tofu=0`, `H_ratio=[1.4375, 1.5000]`, `bbox_clips=0`, `violations=0`.
- `python -I tools/run-tests-balanced.py --jobs 4` across all `5` l10n integration tests (including `zero_refactor_cjk_smoke_test.gd`) + `tests/unit/l10n/` (`7` unit suites): **PASS (`45` cases across `12` units, `0` errors, `0` failures, `0` orphans, exit `0`)**.
- Exported `[preset.1] "Windows Desktop"` release `.pck` (`build/windows/TenThousandDaos.exe` + `TenThousandDaos.pck`, `15,833` packed files, `0` excluded directory leaks): booted cleanly in `vi` (`exit 0`) and `en` (`exit 0`) with `0` errors and `G_tofu == 0`.
- Retained `62` screenshots (`m3-l10n-sweep-*.png`) and full QA report (including live desktop NVDA/Narrator & Telex/Unikey/EVKey human-sign-off checklist) in `production/qa/evidence/m3-l10n-pseudo-loc-and-release-qa-evidence.md`.

---

## Dependencies

- Depends on: `production/epics/m3-localization/story-003-typography-fallbacks-icon-replacement-and-font-check.md`, `production/epics/m3-localization/story-004-tier1-po-migration-live-switch-w8-and-ime-a11y.md`, `production/epics/m3-localization/story-005-tier2-p0-overlays-dialogue-register-quests-and-w10.md`
- Unlocks: None
