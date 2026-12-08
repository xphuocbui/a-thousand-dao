# Epic: Audio Integration (Âm Thanh & Nhạc Nền)

> **Milestone**: M3 (Localization, Audio & Scoped Alpha `#39` The Way — Decoupled M3b)
> **Layer**: Presentation
> **GDD**: `design/audio/` *(external audio thread handoff — `design/audio/music-direction.md`, `design/audio/music-generation-process.md`, plus `prototypes/audio/`)*
> **UX Spec**: `design/ux/game-menu.md` (Settings audio controls), `design/accessibility-requirements.md`
> **Architecture Module**: Presentation — Audio Bus/Mixer & Playback (`src/ui/audio/`, `src/ui/settings/player_settings.gd`, `default_bus_layout.tres`, `assets/data/audio_config.json`)
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-12-02`)
> **Status**: Complete (4/4 Stories Done — 2026-12-08)
> **Stories**: 4 stories (4 Done, 0 Ready):
> - `story-001-audio-bus-layout-and-dropin-catalog.md` — **Done** (5-bus layout, `export_presets.cfg`, `audio_config.json`, `assets/audio/` drop-in layout & `AudioBusController` + `AudioCatalog`)
> - `story-002-music-director-and-cue-router.md` — **Done** (Paradox-style `MusicDirector`, pooled `AudioCueRouter`, and `AudioManager` facade)
> - `story-003-settings-audio-controls-and-mapscreen-wiring.md` — **Done** (`ui_windows.json` audio settings, `GameMenu` percentage sliders, `en`/`vi` `.po` l10n, and `MapScreen` presentation hooks)
> - `story-004-final-track-dropin-and-mix-verification.md` — **Done** (66 `-18 LUFS` OGG music tracks across 9/9 pools incl. 22 Great Sect themes, 5 Map Ambience loops, 23/23 SFX + 9/9 UI + 10 Cinema SFX; `10/10` GdUnit4 PASS, `122/122` review MP3s)

## Overview

Integrates the finalized audio architecture, music/SFX asset packages, and mixer buses produced by the separate active audio thread (`design/audio/` and `prototypes/audio/`) into the Godot 4.7.1 Presentation layer as decoupled sub-milestone **M3b**. Wires the Godot audio bus layout (`Master`, `Music`, `Ambience`, `SFX`, `UI`), biome and map ambient music routing, combat and tribulation SFX triggers, and UI interaction feedback (window open/close, turn settle, breakthrough, toast cues) strictly as a pure Presentation listener consuming `ADR-0006` `result.events` and UI interactions — with zero calls into `WorldDB`, zero mutation of `GameSession`, and zero consumption of `session.rng`.

Persists per-bus volume sliders and mute controls inside `PlayerSettings` (`user://settings.cfg`, wired into `GameMenu` Settings), enforces Godot 4.7.1 audio constraints (`AudioStreamPlayer2D.area_mask` defaults to `0` and must explicitly set layer `1` if any `audio_bus_override` area is used; removed `AudioEffectSpectrumAnalyzer.tap_back_pos` is forbidden), and verifies both headless CI silence/null-safety (`--headless` exits `0` with `0` missing resource/bus errors) and live desktop playback + `[preset.1] "Windows Desktop"` `.pck` packaging.

### Explicit Non-Goals / Phase D Deferrals
- **Do NOT author or regenerate music/SFX assets inside this epic** — composition and sound design remain owned by the separate audio thread (`design/audio/`, `prototypes/audio/`).
- **Voice-over (VO) pipelines and spatial 3D audio** are out of scope for this 2D turn-based game.
- **If the external audio handoff lags**, `m3-localization` and `m3-the-way-alpha` proceed independently; audio integrates cleanly as M3b without blocking Alpha code milestones.

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|------------------|-------------|
| `ADR-0006: GameSession Facade & Frontend Rule` | Audio triggers strictly in `src/ui/` from `GameSession` action return payloads (`result.events`) and UI interaction callbacks — zero simulation coupling, zero `WorldDB` imports, and zero `session.rng` draws. | MEDIUM |
| `ADR-0012: Data-Driven Config & Worker Snapshot Contract` | Any audio event/cue mapping tables in `assets/data/` load through frozen `DataRegistry`/`GameData` (schema-validated, pure JSON, zero direct `FileAccess` reads in `src/`). | MEDIUM |

*(Engine-specific Godot 4.7.1 audio risk per `docs/architecture/architecture.md:25` and `docs/architecture/control-manifest.md:211, 227`: **MEDIUM** — `AudioStreamPlayer2D.area_mask` defaults to `0`, and `AudioEffectSpectrumAnalyzer.tap_back_pos` was removed in 4.7.)*

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| `TR-session-001` | Frontends reach the world only through GameSession; reads are copies that never write; a frontend runs at most one action or job at a time, off the main thread | `ADR-0006` ✅ |
| `TR-sim-001` | Everything is deterministic from the seed: the same seed and actions give the same life | `ADR-0002`, `ADR-0006`, `ADR-0012` ✅ |

*(Note: `docs/architecture/tr-registry.yaml` has no dedicated `TR-audio-*` entry; System `#38` Audio is tracked as Full Vision / external audio thread and must strictly uphold `TR-session-001` and `TR-sim-001`.)*

## Owned Scenario Warnings

None directly owned in `W1–W10`.

## Definition of Done

- Every story implemented, reviewed and closed with `/story-done`
- Finalized audio bus layout, biome ambience, combat cues, and UI SFX cues integrated from the audio thread handoff without modifying gameplay rules or `session.rng`
- Volume and mute controls wired in `GameMenu` Settings and verified to persist cleanly across restarts via `PlayerSettings` (`user://settings.cfg`)
- Godot 4.7.1 audio checks pass: explicit `area_mask` verification where `audio_bus_override` is used, zero usage of removed `AudioEffectSpectrumAnalyzer.tap_back_pos`, and `ui_frontend_rule_test.gd` passing
- Headless smoke boot (`--headless`) and live desktop run-and-observe pass with `0` missing audio resource or bus errors, including `[preset.1] "Windows Desktop"` `.pck` export verification and retained Settings UI screenshot in `production/qa/evidence/`
