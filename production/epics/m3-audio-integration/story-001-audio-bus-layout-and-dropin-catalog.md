# Story 001: Audio Bus Layout, Drop-In Config & `AudioCatalog`

> **Epic**: Audio Integration (Âm Thanh & Nhạc Nền — M3b)
> **Status**: Done
> **Layer**: Presentation
> **Type**: Config/Data + Logic
> **Estimate**: S
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/audio/music-direction.md` (§2 Pools, §4 Data shape, §6 Asset pipeline)
**Engine Reference**: `docs/engine-reference/godot/modules/audio.md` (Godot 4.7.1 — non-spatial `AudioStreamPlayer` only, zero `AudioEffectSpectrumAnalyzer.tap_back_pos`)
**ADRs**: `ADR-0006` (Frontend Rule), `ADR-0012` (Pure JSON data via `DataRegistry`/`GameData`)

## Acceptance Criteria

- [x] `default_bus_layout.tres` defines the 5-bus mixer hierarchy (`Master`, `Music`, `Ambience`, `SFX`, `UI` all routed to `Master`) and loads cleanly in `project.godot` under Godot 4.7.1 with zero warnings.
- [x] `export_presets.cfg` `[preset.1]` ("Windows Desktop") adds `*.ogg, *.mp3, *.wav, *.tres` to `include_filter` while preserving all existing extensions.
- [x] `assets/data/audio_config.json` (`schema_version: 1`, pure JSON) defines buses, supported extensions, 9 music pools, ambience pools, 20 SFX cues, and 9 UI cues, validating cleanly through `DataRegistry.load_dir("res://assets/data")` and recursive `freeze()`.
- [x] All 12 drop-in folders under `assets/audio/` exist with `.gitkeep` placeholders and `assets/audio/README.md` documents exact folder paths, `-18 LUFS` `ffmpeg` OGG normalization, filename-to-title derivation, and optional metadata overrides.
- [x] `src/ui/audio/audio_bus_controller.gd` (`AudioBusController`) converts `[0, 100]` percentages to dB (`-80.0` at `<= 0`) and safely applies `PlayerSettings` to `AudioServer` in both live and headless dummy-driver runs.
- [x] `src/ui/audio/audio_catalog.gd` (`AudioCatalog`) auto-discovers `.ogg`/`.mp3`/`.wav` files across editor filesystems and exported `.pck` `.import` stubs (stripping `.import` and deduplicating), supports single-file and subfolder multi-variant SFX/UI cues, derives clean "Now Playing" titles, and lazy-loads streams silently with zero errors when folders are empty.

## Deliverables

- `default_bus_layout.tres`
- `project.godot`
- `export_presets.cfg`
- `assets/data/audio_config.json`
- `assets/audio/README.md` + 12 `.gitkeep` folders
- `src/ui/audio/audio_bus_controller.gd`
- `src/ui/audio/audio_catalog.gd`
