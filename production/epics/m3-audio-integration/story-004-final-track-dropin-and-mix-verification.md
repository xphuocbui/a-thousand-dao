# Story 004: Final Audio Track Drop-In, Mix Verification & Export Smoke

> **Epic**: Audio Integration (Âm Thanh & Nhạc Nền — M3b)
> **Status**: Done
> **Layer**: Presentation
> **Type**: Visual/Feel + QA Verification
> **Estimate**: S
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-08
> **Completed**: 2026-12-08

## Context

**External Handoff**: Separate audio production thread (`design/audio/music-direction.md`, `prototypes/audio/`) owns music composition and SFX/UI sound selection. All Godot runtime buses, drop-in folder discovery, Paradox-style `MusicDirector`, pooled `AudioCueRouter`, Settings UI sliders, and Windows Desktop `.pck` export filters are already complete in Stories 001–003.

## Acceptance Criteria

- [x] Normalize approved music tracks to `-18 LUFS` integrated (`<= -1.5 dBTP`) `.ogg` using the `ffmpeg` command in `assets/audio/README.md` and drop them into their target folders under `assets/audio/music/<pool>/` (plus optional `sects/<sect_key>/`), `assets/audio/ambience/map_default/`, `assets/audio/sfx/`, and `assets/audio/ui/`.
- [x] Optional: add custom display titles, pool weights, or provenance (`source`, `generated`) overrides to `assets/data/audio_config.json` `music.tracks` if any track needs metadata beyond its filename-derived title.
- [x] Run Godot editor / `--headless --import` so `.import` files generate cleanly for every dropped audio asset, and verify live desktop playback across:
  - Default `map_peace` (+ `map_peace_solo` / `map_peace_medieval`) cycling with `4–12 s` silence gap and "Now Playing" toast.
  - Pool priority transitions (Menu / War / Tribulation / Succession) honoring `interrupts` and `4 s` fade-out.
  - All 6 Settings controls (`Mute all audio`, `Master`, `Music`, `Ambience`, `SFX`, `UI`) adjusting live audio output and persisting across restart in `user://settings.cfg`.
- [x] Export `[preset.1]` ("Windows Desktop") and confirm dropped `.ogg`/`.mp3`/`.wav` assets pack cleanly into the `.pck` and play back in the exported binary with zero missing-resource errors.
- [x] Retain Settings UI screenshot evidence in `production/qa/evidence/` and close `m3-audio-integration`.

## Verified Evidence (2026-12-08)

- **Music Pools (`66` live tracks across `9/9` pools, normalized `-18 LUFS` OGG):** `sect_theme: 22` across all 7 Great Sects (including 4 Imperial *Thiên Xu Tông* themes), `map_peace`, `map_peace_medieval`, `combat_normal`, `combat_boss`, `tribulation`, `event_special`, `title`, and `ui_calm`.
- **Map Ambience (`5` seamless 22s `-26 LUFS` loops):** deployed under `assets/audio/ambience/map_default/` with `ambience.rotate_sec: 120.0`.
- **SFX & UI Cues:** `23/23` gameplay SFX cues + `9/9` UI cues + `10` `-16 LUFS` Combat Cinema & Material Ward SFX (`assets/audio/sfx/combat/cinema/`).
- **Verification Runs:**
  - `python -I tools/audio/install_audio.py status` — 100% pools/cues populated.
  - `prototypes/audio/review/serve.py --check` — `122/122` MP3s verified.
  - GdUnit4 audio suites (`audio_integration_test.gd` + `ui_audio_dropin_and_settings_test.gd`) — `10/10 PASS`.
