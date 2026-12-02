# Story 004: Final Audio Track Drop-In, Mix Verification & Export Smoke

> **Epic**: Audio Integration (Âm Thanh & Nhạc Nền — M3b)
> **Status**: Ready
> **Layer**: Presentation
> **Type**: Visual/Feel + QA Verification
> **Estimate**: S
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**External Handoff**: Separate audio production thread (`design/audio/music-direction.md`, `prototypes/audio/`) owns music composition and SFX/UI sound selection. All Godot runtime buses, drop-in folder discovery, Paradox-style `MusicDirector`, pooled `AudioCueRouter`, Settings UI sliders, and Windows Desktop `.pck` export filters are already complete in Stories 001–003.

## Acceptance Criteria

- [ ] Normalize approved music tracks to `-18 LUFS` integrated (`<= -1.5 dBTP`) `.ogg` using the `ffmpeg` command in `assets/audio/README.md` and drop them into their target folders under `assets/audio/music/<pool>/` (plus optional `sects/<sect_key>/`), `assets/audio/ambience/map_default/`, `assets/audio/sfx/`, and `assets/audio/ui/`.
- [ ] Optional: add custom display titles, pool weights, or provenance (`source`, `generated`) overrides to `assets/data/audio_config.json` `music.tracks` if any track needs metadata beyond its filename-derived title.
- [ ] Run Godot editor / `--headless --import` so `.import` files generate cleanly for every dropped audio asset, and verify live desktop playback across:
  - Default `map_peace` (+ `map_peace_solo` / `map_peace_medieval`) cycling with `4–12 s` silence gap and "Now Playing" toast.
  - Pool priority transitions (Menu / War / Tribulation / Succession) honoring `interrupts` and `4 s` fade-out.
  - All 6 Settings controls (`Mute all audio`, `Master`, `Music`, `Ambience`, `SFX`, `UI`) adjusting live audio output and persisting across restart in `user://settings.cfg`.
- [ ] Export `[preset.1]` ("Windows Desktop") and confirm dropped `.ogg`/`.mp3`/`.wav` assets pack cleanly into the `.pck` and play back in the exported binary with zero missing-resource errors.
- [ ] Retain Settings UI screenshot evidence in `production/qa/evidence/` and close `m3-audio-integration`.
