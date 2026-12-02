# Story 003: Settings Audio Controls, L10n (`en`/`vi`) & `MapScreen` Wiring

> **Epic**: Audio Integration (Âm Thanh & Nhạc Nền — M3b)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI + Integration
> **Estimate**: S
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**UX Spec**: `design/ux/game-menu.md` (Settings audio volume controls, accessibility, `TooltipLayer.set_tip()`)
**ADRs**: `ADR-0005` (`TooltipLayer`, zero built-in `tooltip_text`), `ADR-0006` (Presentation-only `MapScreen` hooks), `ADR-0010` (100% dependency-injected `Loc`, `en.po`/`vi.po` coverage `C_ui = 1.0000`, no static `locale.options`), `ADR-0012` (`ui_windows.json` settings schema)

## Acceptance Criteria

- [x] `assets/data/ui_windows.json` registers `audio_mute` (`false`), `audio_master`, `audio_music`, `audio_ambience`, `audio_sfx`, and `audio_ui` (`default: 80`, `min: 0`, `max: 100`) under `"settings"`, while keeping `"locale"` free of static `"options"`.
- [x] `src/ui/windows/game_menu.gd` renders localized labels for all 6 audio controls, formats `audio_*` sliders as `"%d%%"` with `step = 5.0` (preserving `"%.2f s"` / `step = 0.05` on tooltip timing sliders), sets `accessibility_name`, and registers `TooltipLayer.set_tip()` with zero built-in `tooltip_text`.
- [x] `assets/l10n/ui/en.po` and `assets/l10n/ui/vi.po` contain all 6 `ui.menu.audio_*` keys plus `ui.audio.now_playing`, passing `tools/l10n/run_l10n_ci.py` with `C_ui("en") == 1.0` and `C_ui("vi") == 1.0`.
- [x] `src/ui/greybox/map_screen.gd` owns and configures `_audio := AudioManager.new()` from `gd.file("audio_config")` + `_settings`, applies audio settings in `_apply_settings()`, wires presentation-only UI/SFX/ambience/music-context hooks (menu, Z6 windows, refusals, save results, toasts, actions, events, fight/tribulation/succession states, and optional "Now Playing" toast only when a real track plays), and passes `ui_frontend_rule_test.gd`, `ui_no_builtin_tooltips_test.gd`, and `ui_game_menu_test.gd`.

## Deliverables

- `assets/data/ui_windows.json`
- `src/ui/windows/game_menu.gd`
- `assets/l10n/ui/en.po`
- `assets/l10n/ui/vi.po`
- `src/ui/greybox/map_screen.gd`
