# Story 004: Tier-1 `.po` Catalogs, 100% `Loc.t()` UI Migration, Live Switch Settings (`W8`), AccessKit & IME Safety

> **Epic**: Localization & Hán-Việt Glossary (Bản Địa Hóa & Từ Điển Hán-Việt) (`m3-localization`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/localization.md` (`#34`, Phases L2–L3 — Rules 3, 5, 8, 11, 12, 13; Formulas F1, F2, F6; `AC-L10N-10`, `AC-L10N-11`, `AC-L10N-12`, `AC-L10N-16`, `AC-L10N-20`; `L10N-B01`, `L10N-B05`, `L10N-B06`, `L10N-B09`; Owned Warning `W8`)
**Requirement**: `TR-l10n-001`, `TR-ui-001`, `TR-ui-002`, `TR-save-004`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0010: String Externalization, Localization, and TextNorm`, `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade and Frontend Rule`, `ADR-0011: Save Format and WorldDB Persistence`, `ADR-0013: StatSheet, Provider Interface, and Realm Ladder Contract`, `ADR-0002: Random Streams`
**ADR Decision Summary**: Externalizes 100% of `src/ui/` and `#35` Guidance strings into Tier-1 Gettext `assets/l10n/ui/vi.po` & `en.po` routed exclusively through dependency-injected `loc.t()`/`loc.tn()` (banning bare `tr()` via `tools/l10n/lint_strings.py`), wires `PlayerSettings.locale` live switching (`< 50 ms`, blocked during active `BackgroundCall`, `0` `WorldDB`/RNG mutations) with `W8` typed `{year, season, realm_index, stage}` in `meta/<slot>.json`, mounts Godot 4.7.1 AccessKit `LIVE_POLITE` announcements with tri-state `== 1` queries, and ships `InputGuards` Vietnamese Telex/Unikey/EVKey IME + `Esc` focus protection.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: HIGH risk on Godot 4.7.1 (`ADR-0010` Probes #4 & #5, `ADR-0005`, `VERSION.md`): (1) `Control.accessibility_live` moved in Godot 4.7 from `DisplayServer.AccessibilityLiveMode` to `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF = 0`, `LIVE_POLITE = 1`, `LIVE_ASSERTIVE = 2`); (2) `DisplayServer.accessibility_should_increase_contrast()`, `accessibility_should_reduce_animation()`, `accessibility_should_reduce_transparency()`, and `accessibility_screen_reader_active()` return tri-state `int` (`1`, `0`, `-1`) — `-1` is truthy in GDScript, so every check **must** compare strictly against `== 1`; (3) `DisplayServer.ime_get_text()` and `ime_get_selection()` log engine `ERROR`s in headless CI unless guarded by `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):`; (4) on Windows, Unikey and EVKey bypass TSF preedit and inject synthetic `Backspace` + `WM_CHAR`, making the `LineEdit`/`TextEdit` focus check authoritative alongside the `FEATURE_IME`-gated preedit check; (5) load `.po` directly as `Translation` into `TranslationServer.get_or_add_domain(&"game_ui")`, never via `OptimizedTranslation.generate()`.

**Control Manifest Rules (this layer)**:
- Required: Construct `Loc` at `MapScreen` and inject it across all windows, HUD widgets (`ResourceBox.set_resource_name()`), `TooltipLayer`, `WikiData`, `DialogueVoice`, and `LlmService`; route 100% of `src/ui/` strings through `loc.t()`/`loc.tn()`/`loc.resolve_data()`/`loc.fmt.*`; inject `l10n_config.json:enabled_locales` into `PlayerSettings` before `_clamp()`; block live locale switches while `BackgroundCall` is busy (`loc.t("err.busy.season_resolving")`); persist raw typed `{year, season, realm_index, stage}` in `meta/<slot>.json` (`W8`) alongside fallback display strings via typed allowlist; set `Control.accessibility_live = AccessibilityServer.LIVE_POLITE`; compare `DisplayServer.accessibility_*()` strictly to `== 1`; guard `DisplayServer.ime_get_text()`/`ime_get_selection()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`.
- Forbidden: Never call bare `tr()`, `tr_n()`, or `TranslationServer.translate()` in `src/ui/`; never call `Breakdown._fmt()` or `Breakdown.fmt()` in `src/ui/`; never test GDScript truthiness on `DisplayServer.accessibility_*()` or call `ime_get_text()` without `FEATURE_IME`; never connect `src/ui/` to `GameSession` signals or reference `WorldDB` in `src/ui/`; never write 2-branch locale switches (`if locale == "vi"` / `locale.begins_with("vi")`) in `src/`; never mutate `WorldDB` or `session.rng` on locale switch.
- Guardrail: Live locale switch (`TranslationDomain` swap + lazy overlay clear/rebind + UI refresh) completes in `< 50 ms`; `GameMenu._save_rows()` sidecar scan `< 200 ms`; main-thread UI frame time `<= 16.7 ms` (never `> 33 ms`).

---

## Acceptance Criteria

*From GDD `design/gdd/localization.md` (Phases L2–L3 — Rules 3, 5, 8, 11, 12, 13; `AC-L10N-10`, `AC-L10N-11`, `AC-L10N-12`, `AC-L10N-16`, `AC-L10N-20`; Owned Warning `W8`), scoped to this story:*

- [x] **AC-1 (Tier-1 `vi.po` & `en.po` catalogs, 100% `Loc.t()`/`Loc.tn()` `src/ui/` migration & `lint_strings.py` — `AC-L10N-10`, `AC-L10N-11`)**: Author complete Tier-1 Gettext catalogs `assets/l10n/ui/vi.po` (`Plural-Forms: nplurals=1; plural=0;`) and `assets/l10n/ui/en.po` (`Plural-Forms: nplurals=2; plural=(n != 1);`) covering 100% of `src/ui/` chrome, tooltips, HUD readouts, errors, AccessKit strings, `#35` Guidance keys (`alert.*`, `hint.*`, `delta.*`, `odds.*`), and M2 Achievements keys (`ui.codex.book.achievements`, `ui.achievements.cat.*`, `toast.achievement.unlocked`, `reason_key`/`params`) with semantic dot-keys, named `{token}` placeholders, and `msgctxt` disambiguation (`realm_layer`/`tech_layer`, `sect_rank`/`item_provenance`, `tight_hud`/`rich_header`, `season_summer`/`grade_lower`); construct `Loc` at `MapScreen` and inject across all `src/ui/` surfaces, migrating 100% of `~1,830` `tr()` sites and unwrapped strings to `loc.t()`/`loc.tn()`/`loc.fmt.*` (retiring `hud_readouts.gd:39,74`, `rankings_window.gd:265-269`, `news_window.gd:292-298`, `map_screen.gd:3535`/`game_window.gd:401` `Breakdown._fmt`, `dao_do_screen.gd:589,621-622`, `abode_screen.gd:424-425`, `character_window.gd:1809` `.get_slice(" (", 0)`, and `codex.gd:351`); ship `tools/l10n/lint_strings.py` asserting `C_ui("vi") == C_ui("en") == 1.0`, `0` bare `tr()`/`tr_n()`/`TranslationServer.translate()` in `src/ui/`, `0` 2-branch locale switches, `0` positional `%s`/`%d` or banned concats/slicing, and `100%` semantic `{token}` parity.
- [x] **AC-2 (`PlayerSettings.locale` boot detection, native-script Language UI, `< 50 ms` live switch & `W8` typed `meta/<slot>.json` — `AC-L10N-12`, `W8`)**: At boot, dynamically inject `l10n_config.json:enabled_locales` (plus `"en_PSEUDO"` when `--dev-locales` or `--locale=en_PSEUDO` is active) into `PlayerSettings` before `_clamp()` runs; when `not settings.is_stored("locale")`, detect `OS.get_locale_language()` (`"vi"` → `"vi"`, enabled `"zh_TW"`/`"zh_CN"`, else `"en"`); expose the Language selector in `GameMenu` → Settings with native-script labels (`"Tiếng Việt"`, `"English"`, future `"简体中文"`/`"繁體中文"`). On `PlayerSettings.set_value("locale", new_locale)`: refuse with `loc.t("err.busy.season_resolving")` while `BackgroundCall` is active; otherwise swap domain/overlays in `< 50 ms`, emit `loc.locale_changed(new_locale)`, refresh `MapScreen` HUD (adding `ResourceBox.set_resource_name()`), open `WindowHost`/`FullScreenHost` windows (including 11th Achievements tab without incrementing Life-1 onboarding `screen_open`/`hint_shown`), queued `(key, params)` HUD toasts, `TooltipLayer` (closing transient hover tips while re-rendering locked tooltips and open blocking Event Cards/Mercy modals in place without dismissal or choice/odds reset), `GameSession._read_cache`, `WikiData`, `DialogueVoice`, and dormant `LlmService.language` with `0` `WorldDB` writes and `0` `session.rng` draws. Resolve **Owned Warning W8** by persisting raw typed `{year, season, realm_index, stage}` alongside fallback display strings in `meta/<slot>.json` (merged via typed allowlist) so `GameMenu` Load list re-renders dates and realms cleanly on mid-save locale switches.
- [x] **AC-3 (Godot 4.7.1 AccessKit `LIVE_POLITE` live region & tri-state `== 1` queries — `AC-L10N-20`, `ADR-0010` §5)**: Implement `src/ui/input/input_guards.gd` (`class_name InputGuards extends RefCounted`) providing `is_screen_reader_active()`, `should_increase_contrast()`, `should_reduce_animation()`, and `should_reduce_transparency()` that compare `DisplayServer.accessibility_*()` strictly against `== 1` (never truthiness); mount a dedicated visually hidden live-region `Label` on `MapScreen` with `accessibility_live = AccessibilityServer.LIVE_POLITE` announcing `loc.t("a11y.locale_switched", {"locale_name": native_name})` on `locale_changed` and draining startup `CodexStore.take_notice()`/`AchievementStore.take_notice()` quarantine notices; update `ResourceBox` and HUD/window `accessibility_name` strings immediately on `locale_changed` (including full spoken spirit-stone amounts and lifespan warnings).
- [x] **AC-4 (Vietnamese Telex/VNI/Unikey/EVKey IME hotkey suppression & `Esc` focus guard — `AC-L10N-16`)**: Implement `InputGuards.is_text_input_active(viewport: Viewport) -> bool` returning `true` whenever (a) `viewport.gui_get_focus_owner()` is `LineEdit` or `TextEdit` (authoritative Windows guard for Unikey/EVKey synthetic `Backspace` + `WM_CHAR`), OR (b) `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` is `true` AND (`not DisplayServer.ime_get_text().is_empty()` or `DisplayServer.ime_get_selection().y > 0`), logging `0` engine errors in headless CI; wire `InputGuards.is_text_input_active()` into `MapScreen` single-letter hotkey dispatch (`Q, V, C, I, M, S, J, R, W, B, P, D`) and into `map_screen.gd` / `game_menu.gd` `KEY_ESCAPE` handlers so first `Esc` blurs/cancels the focused `LineEdit` or active IME composition without closing `GameMenu` or the active window.

---

## Implementation Notes

*Derived from `ADR-0010` Decisions 1, 3, & 5, `ADR-0005`, `ADR-0006`, and `ADR-0011`:*

- **`PlayerSettings` dynamic option injection:** Add a clean method `PlayerSettings.set_options(key: String, options: Array) -> void` (or pass dynamic overrides at construction) so `MapScreen` injects `l10n_config.enabled_locales` (plus `"en_PSEUDO"` when `--dev-locales` / `--locale=en_PSEUDO` is present in `OS.get_cmdline_user_args()` or `OS.get_cmdline_args()`) before reading `settings.value("locale")`. Keep `ui_windows.json:settings.locale` strictly as `{"default": "en"}`.
- **Context-tiered EN vs pure Hán-Việt VI (`AC-L10N-10`):** Use `msgctxt "tight_hud"` vs `msgctxt "rich_header"` in `en.po` / `glossary.json` so tight HUD renders `"Spirit Stones"` and `"Lạc Hà Tông"`, rich tooltip/Wiki headers render `"Spirit Stones (Linh Thạch)"` and `"Lạc Hà Tông (落霞宗, Sect of the Drifting Sunset Clouds)"`, and `vi.po` always renders pure Hán-Việt (`"Linh thạch"`, never `"Spirit stones (linh thạch)"`).
- **Live-switch survival (`AC-L10N-12`):** On `loc.locale_changed`: (1) flush `GameSession._read_cache` (via an allowlisted `## Read-only.` cache-invalidation hook or key on locale without mutating simulation state); (2) flush and rebuild `WikiData` cache; (3) call `ResourceBox.set_resource_name(loc.t(...))` on every HUD box; (4) refresh mounted windows via a `refresh_locale()` method without re-firing `open()` (so Life-1 onboarding `screen_open`/`hint_shown` counters never double-increment); (5) close transient hover tips on `TooltipLayer` while rebuilding locked tooltip chain cards and open blocking Event Cards / Mercy modals in place; (6) re-render queued HUD toast records stored as `{key, params}`; (7) sync `LlmService.language = new_locale`.
- **Owned Warning `W8` (`meta/<slot>.json`):** Write raw typed integers `year: int`, `season: int`, `realm_index: int`, `stage: int` into `meta/<slot>.json` alongside existing fallback display strings (validate via typed allowlist + `save_mtime`/`save_size` staleness guard on read). When `GameMenu` renders or re-renders Load rows on `locale_changed`, format date and realm live through `loc.fmt.format_date(year, season)` and localized realm/stage names whenever the typed fields are present, falling back to legacy stored strings for pre-`#34` sidecars.
- **No bare `tr()` CI enforcement:** `tools/l10n/lint_strings.py` scans all `src/ui/**/*.gd` files (excluding comments and explicit `# l10n-ignore` lines) and fails non-zero on any `\btr\s*\(`, `\btr_n\s*\(`, or `TranslationServer\.translate\s*\(`, any 2-branch `locale == "vi"` / `locale.begins_with("vi")` check, any positional `%s`/`%d` in `.po` values, and any semantic `{token}` mismatch between `vi.po` and `en.po` (validating register tokens `{you}`, `{self}`, `{vocative}`, `{vocative_lead}` against `locale_profiles[L].supported_tokens`).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001: `l10n_config.json`, `glossary.json`, `TextNorm` W9, `lint_glossary.py`, `#33`/`#36` decoupling.
- Story 002: `Loc`, `LocaleFormat`, and `en_PSEUDO` engine implementation.
- Story 003: Bundled OFL CJK/symbol subset fonts, `RosewoodTheme` wiring, `tie_kinds` & `24` `src/ui/` symbols, `ui_hud.json` `100 → 112` sync, `font_check.gd`.
- Story 005: Tier-2 P0 bulk domain overlays under `assets/data/l10n/<locale>/`, `DialogueVoice` 12-row register, frozen quest re-rendering (`TR-quests-001`), and `W10` chronicle keys.
- Story 006: Phase L4 P1 deep lore, `world_history.json:text_en` Tier-2 realm cleanup, `en_PSEUDO` visual screenshot sweep, zero-refactor `zh_TW` smoke, live Windows NVDA/IME QA, and `.pck` release export boot.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `assets/l10n/ui/en.po`
- `assets/l10n/ui/vi.po`
- `src/gameplay/meta/codex.gd`
- `src/gameplay/narrative/llm_service.gd`
- `src/ui/dao_do/dao_do_canvas.gd`
- `src/ui/dao_do/dao_do_minimap.gd`
- `src/ui/dao_do/dao_do_screen.gd`
- `src/ui/dao_do/side_tree_view.gd`
- `src/ui/fight/fight_screen.gd`
- `src/ui/fight/fighter_card_view.gd`
- `src/ui/formations/formation_board.gd`
- `src/ui/greybox/map_screen.gd`
- `src/ui/hud/alert_row.gd`
- `src/ui/hud/esc_router.gd`
- `src/ui/hud/hud_readouts.gd`
- `src/ui/hud/onboarding_hint_banner.gd`
- `src/ui/hud/outliner_panel.gd`
- `src/ui/hud/resource_box.gd`
- `src/ui/hud/toast_stack.gd`
- `src/ui/input/input_guards.gd`
- `src/ui/map/map_view.gd`
- `src/ui/placeholder_art.gd`
- `src/ui/settings/player_settings.gd`
- `src/ui/tooltip/tooltip_layer.gd`
- `src/ui/turn/turn_controller.gd`
- `src/ui/windows/abode_screen.gd`
- `src/ui/windows/auction_house.gd`
- `src/ui/windows/barter_window.gd`
- `src/ui/windows/beasts_window.gd`
- `src/ui/windows/centre_window.gd`
- `src/ui/windows/character_window.gd`
- `src/ui/windows/codex_window.gd`
- `src/ui/windows/companion_material_picker.gd`
- `src/ui/windows/focus_comparison.gd`
- `src/ui/windows/full_screen_host.gd`
- `src/ui/windows/game_menu.gd`
- `src/ui/windows/game_window.gd`
- `src/ui/windows/illustrated.gd`
- `src/ui/windows/inventory_window.gd`
- `src/ui/windows/market_window.gd`
- `src/ui/windows/news_window.gd`
- `src/ui/windows/perk_picker_overlay.gd`
- `src/ui/windows/places_panel.gd`
- `src/ui/windows/province_window.gd`
- `src/ui/windows/quests_window.gd`
- `src/ui/windows/rankings_window.gd`
- `src/ui/windows/refining_window.gd`
- `src/ui/windows/relationships_window.gd`
- `src/ui/windows/sect_window.gd`
- `src/ui/windows/succession_screen.gd`
- `src/ui/windows/talisman_screen.gd`
- `src/ui/windows/text_panel.gd`
- `src/ui/windows/tribulation_screen.gd`
- `src/ui/windows/wiki_data.gd`
- `src/ui/windows/wiki_window.gd`
- `src/ui/windows/window_host.gd`
- `tools/l10n/lint_strings.py`
- `tests/integration/l10n/live_locale_switch_and_w8_test.gd`
- `tests/integration/l10n/ime_and_accesskit_guards_test.gd`

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: Tier-1 `.po` completeness, 100% `Loc.t()`/`Loc.tn()` routing, context-tiered EN vs VI, and `lint_strings.py`
  - Given: Populated `assets/l10n/ui/vi.po` and `assets/l10n/ui/en.po` and migrated `src/ui/` scripts
  - When: Running `python -I tools/l10n/lint_strings.py` and resolving Tier-1a/Tier-2/Guidance/Achievement keys in both `vi` and `en`
  - Then: `C_ui("vi") == 1.0`, `C_ui("en") == 1.0`, `0` bare `tr()`/`tr_n()`/`TranslationServer.translate()` in `src/ui/`, `0` 2-branch locale switches, `0` positional `%s`/`%d` or banned concats/slicing, `100%` semantic `{token}` parity, VI renders pure `"Linh thạch"`, EN tight HUD renders `"Spirit Stones"` / `"Lạc Hà Tông"`, EN rich header renders `"Spirit Stones (Linh Thạch)"` / `"Lạc Hà Tông (落霞宗, ...)"`, and all `#35` Guidance alerts/deltas/hints resolve with `0` missing keys
  - Edge cases: Injecting a synthetic bare `tr("foo")` or `if locale == "vi":` into a temp fixture fails `lint_strings.py` non-zero with file and line number

- **AC-2**: First-launch OS detect, `< 50 ms` live switch, modal/locked-tooltip survival, busy guard, and `W8` sidecar re-render
  - Given: (a) Fresh `PlayerSettings` (`not is_stored("locale")`); and (b) mounted `MapScreen` with active `GameSession`, open `CharacterWindow` + `WikiWindow` + `GameMenu` Load list containing a `W8` save sidecar (`{year, season, realm_index, stage}`), a locked tooltip, an open blocking Event Card, queued achievement toast, and `LlmService`
  - When: Booting with injected `enabled_locales`, switching `vi ↔ en` via `PlayerSettings.set_value("locale", ...)` while idle, and attempting a switch while `_busy() == true`
  - Then: Fresh boot honors `OS.get_locale_language()` without overwriting stored values; idle switch completes in `< 50 ms`, emits `loc.locale_changed`, updates `ResourceBox.resource_name`, open windows (without incrementing onboarding counters), `GameMenu` Load list (`W8` localized date/realm), `WikiData`, `LlmService.language`, and re-renders locked tooltips and blocking Event Cards without dismissing them or mutating `session.to_dict()` / `session.rng.state`; busy switch is refused with `loc.t("err.busy.season_resolving")`
  - Edge cases: Legacy pre-`#34` `meta/<slot>.json` without `{year, season, realm_index, stage}` still renders its fallback display strings cleanly

- **AC-3**: AccessKit `LIVE_POLITE` live region and tri-state `== 1` query guards
  - Given: Mounted `MapScreen` with `_a11y_live_region` and headless `InputGuards` accessibility helpers
  - When: Triggering `loc.locale_changed` (`vi ↔ en`), draining a startup quarantine notice, and querying `InputGuards.is_screen_reader_active()`, `should_increase_contrast()`, and `should_reduce_animation()` in headless CI (where `DisplayServer.accessibility_*()` returns `-1`)
  - Then: `_a11y_live_region.accessibility_live == AccessibilityServer.LIVE_POLITE`; `_a11y_live_region.text` updates to localized `a11y.locale_switched` and quarantine notice text; all `InputGuards` accessibility helpers return `false` (never `true` on `-1`); `ResourceBox.accessibility_name` reflects the active locale immediately
  - Edge cases: Switching to the same locale twice does not emit duplicate spurious live-region announcements

- **AC-4**: Vietnamese IME (`FEATURE_IME`-gated) + Unikey/EVKey focus guard and `Esc` blur-before-close
  - Given: Mounted `MapScreen` with a focused `LineEdit` (e.g., `WikiWindow` search, `PlacesPanel` search, or `GameMenu` save slot name) and simulated active IME preedit
  - When: Dispatching single-letter hotkeys (`C, I, M, S, J, R, W, B, Q, V, P, D`), Telex input (`"truc co"` / `"trúc cơ"`), and `KEY_ESCAPE`
  - Then: Zero windows open or toggle while focused or composing, `InputGuards.is_text_input_active()` logs `0` engine errors in headless CI (strictly gated by `FEATURE_IME`), `TextNorm.fold()` matches `"Trúc Cơ"` identically, and the first `Esc` releases `LineEdit` focus / cancels composition without closing `GameMenu` or the parent window
  - Edge cases: A second `Esc` after focus is released closes the active window / `GameMenu` via `EscRouter` normally

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/l10n/live_locale_switch_and_w8_test.gd` and `tests/integration/l10n/ime_and_accesskit_guards_test.gd` pass via headless GdUnit4 + `python -I tools/l10n/lint_strings.py` exits `0`

**Status**: [x] Verified (2026-12-02)

- **Static Lints (Exit 0)**:
  - `python -I tools/l10n/lint_strings.py`: `ok=True`, `C_ui(vi)=1.0000`, `C_ui(en)=1.0000`, `required_keys=2757`, `catalogs(en=3250, vi=3250)`, `violations=0` (negative temp fixtures for bare `tr("foo")` and `if locale == "vi":` verified failing non-zero with file and line).
  - `python -I tools/l10n/lint_glossary.py`: `OK: K_collision = 0`.
- **Measured Live Locale Switch Timing (Mounted `MapScreen`, `< 50 ms` guardrail)**:
  - `en -> vi`: **28.11 ms**
  - `vi -> en`: **33.21 ms**
  - `0` `WorldDB` writes, `0` `session.rng` draws, `0` onboarding `hint_shown` increments, locked tooltip + open blocking Event Card survived in place.
- **Headless GdUnit4 (`python -I tools/run-tests-balanced.py --jobs 4`) — 44/44 PASSED, 0 errors, 0 failures, 0 orphans, exit code 0**:
  - `tests/integration/l10n/live_locale_switch_and_w8_test.gd`: 6/6 PASS
  - `tests/integration/l10n/ime_and_accesskit_guards_test.gd`: 4/4 PASS
  - `tests/unit/l10n/loc_runtime_test.gd`: 3/3 PASS
  - `tests/integration/ui/ui_frontend_rule_test.gd`: 2/2 PASS
  - `tests/integration/ui/ui_no_builtin_tooltips_test.gd`: 1/1 PASS
  - `tests/unit/ui/ui_game_menu_test.gd`: 20/20 PASS
  - `tests/integration/ui/guidance_ui_and_determinism_test.gd`: 8/8 PASS

---

## Dependencies

- Depends on: `production/epics/m3-localization/story-001-l10n-config-glossary-ssot-and-text-norm-w9.md`, `production/epics/m3-localization/story-002-loc-runtime-locale-format-and-pseudo-loc.md`
- Unlocks: `production/epics/m3-localization/story-005-tier2-p0-overlays-dialogue-register-quests-and-w10.md`, `production/epics/m3-localization/story-006-phase-l4-p1-lore-pseudo-loc-sweep-and-release-qa.md`
