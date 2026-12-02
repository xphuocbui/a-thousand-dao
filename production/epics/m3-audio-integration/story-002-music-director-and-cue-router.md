# Story 002: Paradox-Style `MusicDirector`, Pooled `AudioCueRouter` & `AudioManager`

> **Epic**: Audio Integration (Âm Thanh & Nhạc Nền — M3b)
> **Status**: Done
> **Layer**: Presentation
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/audio/music-direction.md` (§2 Pools, §3 Playback rules 1–7)
**Engine Reference**: `docs/engine-reference/godot/modules/audio.md` (pool `AudioStreamPlayer`s, use `finished` signals and `Timer` instead of `_process()` polling, zero `AudioStreamPlayer2D` / `tap_back_pos`)
**ADRs**: `ADR-0006` (zero `WorldDB` imports, zero `GameSession` mutations, zero `session.rng` draws), `ADR-0012` (data-driven timings and pool priorities)

## Acceptance Criteria

- [x] `src/ui/audio/music_director.gd` (`MusicDirector`) implements all Paradox-style playback rules: highest-priority active pool with available tracks wins (weighted tie-break), non-interrupting pool transitions let tracks finish unless `> long_remaining_sec` remains (fading over `fade_sec`), `interrupts: true` pools fade and switch immediately, per-pool `min_repeat_gap` history + previous-pool exclusion prevent immediate repeats, and `gap_min_sec..gap_max_sec` silence gaps run strictly via `finished` signal + one-shot `Timer` (zero `_process()`).
- [x] `MusicDirector` uses its own private presentation-only `RandomNumberGenerator` (injectable seed for unit tests), exposes `skip_track()`, `set_paused()`, `is_paused()`, `set_pool_enabled()`, `current_track()`, emits `track_started` and `pool_changed`, and stays gracefully idle with zero errors when folders are empty.
- [x] `src/ui/audio/audio_cue_router.gd` (`AudioCueRouter`) pre-allocates 8 `&"SFX"`, 4 `&"UI"`, and 2 `&"Ambience"` (A/B crossfade) `AudioStreamPlayer`s with zero runtime node spawning, supports multi-variant cue playback, silently no-ops when cue files are absent, and maps pure-dict `ADR-0006` action results and `result.events` payloads to canonical SFX cues.
- [x] `src/ui/audio/audio_manager.gd` (`AudioManager`) provides a single clean Presentation facade owning `AudioBusController`, `AudioCatalog`, `MusicDirector`, and `AudioCueRouter`, wiring `PlayerSettings.changed` and forwarding `music_track_started` / `music_pool_changed`.

## Deliverables

- `src/ui/audio/music_director.gd`
- `src/ui/audio/audio_cue_router.gd`
- `src/ui/audio/audio_manager.gd`
